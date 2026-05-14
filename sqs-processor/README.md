# SQS -> Step Functions Processor

This project deploys an SQS queue with DLQ, an EventBridge Pipe to Step Functions, a DynamoDB table for good messages, and SNS alerts for bad messages and DLQ alarms.

## Prerequisites

- AWS CLI configured for your account
- Permissions to create SQS, SNS, Step Functions, DynamoDB, IAM, CloudWatch Logs

## Configure region

The CloudFormation commands below deploy to `ap-southeast-1`. Change the `--region` value if you want a different region.

## CloudFormation workflow

Use the generated template [sqs-processor.yaml](sqs-processor.yaml).

```
aws cloudformation deploy \
	--template-file sqs-processor.yaml \
	--stack-name sqs-pipe-sfn-processor \
	--region ap-southeast-1 \
	--capabilities CAPABILITY_NAMED_IAM \
	--parameter-overrides \
		AdminEmail="your-email@example.com" \
		Environment="prod" \
		ProjectName="sqs-pipe-sfn-processor" \
	--no-fail-on-empty-changeset
```

After deploy, confirm the SNS subscription email.

## Send test messages (PowerShell)

```
$STACK_NAME="sqs-pipe-sfn-processor"
$REGION="ap-southeast-1"
$QUEUE_URL = aws cloudformation describe-stacks `
	--stack-name $STACK_NAME `
	--region $REGION `
	--query "Stacks[0].Outputs[?OutputKey=='PrimaryQueueUrl'].OutputValue" `
	--output text

@'
[
	{"Id":"msg1","MessageBody":"{\"messageId\":\"id-001\",\"status\":\"good\",\"data\":\"Order confirmed for user Alice\"}"},
	{"Id":"msg2","MessageBody":"{\"messageId\":\"id-002\",\"status\":\"bad\",\"data\":\"Malformed payload - missing required field\"}"},
	{"Id":"msg3","MessageBody":"{\"messageId\":\"id-003\",\"status\":\"good\",\"data\":\"Payment processed for order #5001\"}"},
	{"Id":"msg4","MessageBody":"{\"messageId\":\"id-004\",\"status\":\"bad\",\"data\":\"Unknown event type received\"}"},
	{"Id":"msg5","MessageBody":"{\"messageId\":\"id-005\",\"status\":\"good\",\"data\":\"User signup completed for Bob\"}"},
	{"Id":"msg6","MessageBody":"{\"messageId\":\"id-006\",\"status\":\"bad\",\"data\":\"Validation failed: email null\"}"},
	{"Id":"msg7","MessageBody":"{\"messageId\":\"id-007\",\"status\":\"good\",\"data\":\"Inventory updated: SKU-789 qty=50\"}"},
	{"Id":"msg8","MessageBody":"{\"messageId\":\"id-008\",\"status\":\"bad\",\"data\":\"Duplicate transaction detected\"}"},
	{"Id":"msg9","MessageBody":"{\"messageId\":\"id-009\",\"status\":\"good\",\"data\":\"Shipping label created for order #5002\"}"},
	{"Id":"msg10","MessageBody":"{\"messageId\":\"id-010\",\"status\":\"good\",\"data\":\"Refund approved for user Charlie\"}"}
]
'@ | Set-Content -Path .\batch.json

aws sqs send-message-batch `
	--queue-url $QUEUE_URL `
	--region $REGION `
	--entries file://batch.json
```

## Verify results (PowerShell)

```
$TABLE_NAME = aws cloudformation describe-stacks `
	--stack-name $STACK_NAME `
	--region $REGION `
	--query "Stacks[0].Outputs[?OutputKey=='DynamoTableName'].OutputValue" `
	--output text

$DLQ_URL = aws cloudformation describe-stacks `
	--stack-name $STACK_NAME `
	--region $REGION `
	--query "Stacks[0].Outputs[?OutputKey=='DeadLetterQueueUrl'].OutputValue" `
	--output text

aws dynamodb scan `
	--table-name $TABLE_NAME `
	--region $REGION `
	--query "Items[*].{messageId:messageId.S,status:status.S,data:data.S}" `
	--output table

aws sqs get-queue-attributes `
	--queue-url $DLQ_URL `
	--region $REGION `
	--attribute-names ApproximateNumberOfMessages `
	--query "Attributes" `
	--output table
```

## Cost visibility

Resources are tagged with `Project = sqs-pipe-sfn-processor`. Enable Cost Allocation Tags in Cost Explorer and filter by this tag to see total spend.
