# PR Description

Closes #1

## Dependencies

- None

## What does this PR do?

Implements a serverless SQS message processing pipeline that routes valid messages to DynamoDB and invalid messages to admin email. Uses EventBridge Pipes + Step Functions Express with AWS SDK integrations and no compute resources (no Lambda/EC2/ECS).

## Type of Change

- Bug fix
- New feature
- Refactor
- Documentation

## What was changed

### Architecture

SQS (batch 5) -> EventBridge Pipe -> Step Functions Express
|- Valid -> DynamoDB
`- Invalid -> SNS Email

### Key decisions

- Step Functions uses arn:aws:states:::dynamodb:putItem and arn:aws:states:::sns:publish (no Lambda)
- Express workflow with FIRE_AND_FORGET invocation for EventBridge Pipes
- Choice state routes on parsedBody.status == "good"
- Batch size 5, Map MaxConcurrency 10 to handle 10+ concurrent messages
- Resources are prefixed by ProjectName (default: trainee-najmul) and deployed to ap-southeast-1

### Files changed

- sqs-processor.yaml - CloudFormation template (SQS, DynamoDB, SNS, Step Functions, EventBridge Pipe, IAM)
- README.md - CloudFormation-only run and deploy instructions

## Changelog

Feature: Serverless message processing pipeline routes valid JSON to DynamoDB, invalid to email alerts. Zero compute resources, deployed to ap-southeast-1.

## How to Test

### Deploy

```
aws cloudformation deploy --template-file sqs-processor.yaml --stack-name sqs-pipe-sfn-processor --region ap-southeast-1 --capabilities CAPABILITY_NAMED_IAM --parameter-overrides AdminEmail="your-email@example.com" Environment="prod" ProjectName="trainee-najmul" --no-fail-on-empty-changeset
```

Confirm the SNS subscription email.

### Test (sends 10 messages: 6 good, 4 bad)

See README.md "Send test messages (PowerShell)".

### Verify

See README.md "Verify results (PowerShell)".

Expected: 6 items in DynamoDB and email alerts for bad messages.

## Rollback Plan

### Option 1: Stop processing (keeps resources)

```
aws pipes stop-pipe --name trainee-najmul-pipe --region ap-southeast-1
```

### Option 2: Full teardown

```
aws cloudformation delete-stack --stack-name sqs-pipe-sfn-processor --region ap-southeast-1
```

## Checklist

- Code follows style guidelines
- Tests pass (DynamoDB items for good messages, SNS emails for bad messages)
- Documentation updated

## Screenshots

1. DynamoDB table showing good messages with messageId/status/data
2. Email inbox showing multiple bad message alerts
3. EventBridge Pipe config showing Source=SQS, Target=Step Functions, Batch size=5

## Note for Reviewer

Uses Step Functions service integrations to call AWS services directly - satisfies "no compute resources" requirement. Express workflows have limited execution history, but DynamoDB items and SNS alerts confirm successful processing.
