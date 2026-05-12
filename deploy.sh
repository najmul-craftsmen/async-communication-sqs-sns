#!/bin/bash
# =============================================================================
# deploy-and-test.sh
# Usage:
#   chmod +x deploy-and-test.sh
#   ./deploy-and-test.sh deploy          # deploy the stack
#   ./deploy-and-test.sh test            # send 10 test messages
#   ./deploy-and-test.sh verify          # check DDB + SFN results
#   ./deploy-and-test.sh destroy         # tear down everything
# =============================================================================

set -e  # exit on any error

# ── CONFIG (edit these) ──────────────────────────────────────────────────────
STACK_NAME="sqs-pipe-sfn-processor"
REGION="ap-southeast-1"                          # change to your region
ADMIN_EMAIL="najmul.hasan@craftsmensoftware.com"    # change to your email
TEMPLATE_FILE="sqs-processor.yaml"
# ─────────────────────────────────────────────────────────────────────────────

# Colours
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

info()    { echo -e "${GREEN}[INFO]${NC} $1"; }
warning() { echo -e "${YELLOW}[WARN]${NC} $1"; }
error()   { echo -e "${RED}[ERROR]${NC} $1"; exit 1; }

# =============================================================================
# DEPLOY
# =============================================================================
deploy() {
  info "Deploying stack: $STACK_NAME to region: $REGION"

  aws cloudformation deploy \
    --template-file "$TEMPLATE_FILE" \
    --stack-name    "$STACK_NAME" \
    --region        "$REGION" \
    --capabilities  CAPABILITY_NAMED_IAM \
    --parameter-overrides \
      AdminEmail="$ADMIN_EMAIL" \
      Environment="prod" \
      ProjectName="$STACK_NAME" \
    --no-fail-on-empty-changeset

  info "Stack deployed successfully!"
  echo ""
  info "Stack Outputs:"
  aws cloudformation describe-stacks \
    --stack-name "$STACK_NAME" \
    --region     "$REGION" \
    --query      "Stacks[0].Outputs[*].{Key:OutputKey,Value:OutputValue}" \
    --output     table

  warning "ACTION REQUIRED: Check your email ($ADMIN_EMAIL) and confirm the SNS subscription!"
}

# =============================================================================
# TEST — send 10 mixed messages (6 good + 4 bad)
# =============================================================================
test_messages() {
  info "Fetching Primary Queue URL from stack outputs..."

  QUEUE_URL=$(aws cloudformation describe-stacks \
    --stack-name "$STACK_NAME" \
    --region     "$REGION" \
    --query      "Stacks[0].Outputs[?OutputKey=='PrimaryQueueUrl'].OutputValue" \
    --output     text)

  if [ -z "$QUEUE_URL" ]; then
    error "Could not get Queue URL. Is the stack deployed?"
  fi

  info "Sending 10 messages (6 good + 4 bad) to: $QUEUE_URL"

  # SQS SendMessageBatch accepts up to 10 messages per call
  aws sqs send-message-batch \
    --queue-url "$QUEUE_URL" \
    --region    "$REGION" \
    --entries '[
      {
        "Id": "msg1",
        "MessageBody": "{\"messageId\":\"id-001\",\"status\":\"good\",\"data\":\"Order confirmed for user Alice\"}"
      },
      {
        "Id": "msg2",
        "MessageBody": "{\"messageId\":\"id-002\",\"status\":\"bad\",\"data\":\"Malformed payload - missing required field\"}"
      },
      {
        "Id": "msg3",
        "MessageBody": "{\"messageId\":\"id-003\",\"status\":\"good\",\"data\":\"Payment processed for order #5001\"}"
      },
      {
        "Id": "msg4",
        "MessageBody": "{\"messageId\":\"id-004\",\"status\":\"bad\",\"data\":\"Unknown event type received\"}"
      },
      {
        "Id": "msg5",
        "MessageBody": "{\"messageId\":\"id-005\",\"status\":\"good\",\"data\":\"User signup completed for Bob\"}"
      },
      {
        "Id": "msg6",
        "MessageBody": "{\"messageId\":\"id-006\",\"status\":\"bad\",\"data\":\"Validation failed: email null\"}"
      },
      {
        "Id": "msg7",
        "MessageBody": "{\"messageId\":\"id-007\",\"status\":\"good\",\"data\":\"Inventory updated: SKU-789 qty=50\"}"
      },
      {
        "Id": "msg8",
        "MessageBody": "{\"messageId\":\"id-008\",\"status\":\"bad\",\"data\":\"Duplicate transaction detected\"}"
      },
      {
        "Id": "msg9",
        "MessageBody": "{\"messageId\":\"id-009\",\"status\":\"good\",\"data\":\"Shipping label created for order #5002\"}"
      },
      {
        "Id": "msg10",
        "MessageBody": "{\"messageId\":\"id-010\",\"status\":\"good\",\"data\":\"Refund approved for user Charlie\"}"
      }
    ]'

  info "10 messages sent! Waiting 15 seconds for EventBridge Pipe to pick them up..."
  sleep 15

  info "Done. Run './deploy-and-test.sh verify' to check results."
}

# =============================================================================
# VERIFY — check DynamoDB + Step Functions executions
# =============================================================================
verify() {
  info "Fetching resource names from stack outputs..."

  TABLE_NAME=$(aws cloudformation describe-stacks \
    --stack-name "$STACK_NAME" \
    --region     "$REGION" \
    --query      "Stacks[0].Outputs[?OutputKey=='DynamoTableName'].OutputValue" \
    --output     text)

  SM_ARN=$(aws cloudformation describe-stacks \
    --stack-name "$STACK_NAME" \
    --region     "$REGION" \
    --query      "Stacks[0].Outputs[?OutputKey=='StateMachineArn'].OutputValue" \
    --output     text)

  echo ""
  info "=== DynamoDB — Good Messages Saved ==="
  aws dynamodb scan \
    --table-name "$TABLE_NAME" \
    --region     "$REGION" \
    --query      "Items[*].{messageId:messageId.S,status:status.S,data:data.S}" \
    --output     table

  echo ""
  info "=== Step Functions — Recent Executions ==="
  aws stepfunctions list-executions \
    --state-machine-arn "$SM_ARN" \
    --region            "$REGION" \
    --max-results       10 \
    --query             "executions[*].{Name:name,Status:status,Start:startDate}" \
    --output            table

  echo ""
  info "=== DLQ — Messages in Dead Letter Queue ==="
  DLQ_URL=$(aws cloudformation describe-stacks \
    --stack-name "$STACK_NAME" \
    --region     "$REGION" \
    --query      "Stacks[0].Outputs[?OutputKey=='DeadLetterQueueUrl'].OutputValue" \
    --output     text)

  aws sqs get-queue-attributes \
    --queue-url      "$DLQ_URL" \
    --region         "$REGION" \
    --attribute-names ApproximateNumberOfMessages \
    --query          "Attributes" \
    --output         table

  echo ""
  warning "Also check your email ($ADMIN_EMAIL) — bad messages trigger SNS alerts."
}

# =============================================================================
# DESTROY — tear down the entire stack
# =============================================================================
destroy() {
  warning "This will DELETE all resources including the DynamoDB table!"
  read -rp "Are you sure? (yes/no): " confirm
  if [ "$confirm" != "yes" ]; then
    info "Cancelled."
    exit 0
  fi

  info "Deleting stack: $STACK_NAME"
  aws cloudformation delete-stack \
    --stack-name "$STACK_NAME" \
    --region     "$REGION"

  info "Waiting for deletion to complete..."
  aws cloudformation wait stack-delete-complete \
    --stack-name "$STACK_NAME" \
    --region     "$REGION"

  info "Stack deleted successfully."
}

# =============================================================================
# ENTRYPOINT
# =============================================================================
case "${1:-}" in
  deploy)  deploy ;;
  test)    test_messages ;;
  verify)  verify ;;
  destroy) destroy ;;
  *)
    echo "Usage: $0 {deploy|test|verify|destroy}"
    echo ""
    echo "  deploy   — Deploy the CloudFormation stack"
    echo "  test     — Send 10 mixed (good/bad) messages to SQS"
    echo "  verify   — Check DynamoDB and Step Functions results"
    echo "  destroy  — Delete the entire stack"
    exit 1
    ;;
esac