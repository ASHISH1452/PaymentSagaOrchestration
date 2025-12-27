#!/bin/bash

set -e

AWS_ENDPOINT="http://localhost:4566"
REGION="us-east-1"
ACCOUNT_ID="000000000000"

mkdir -p artifacts

echo "🚀 Deleting old Lambdas..."
aws lambda delete-function --function-name validatePaymentFn --endpoint-url $AWS_ENDPOINT || true
aws lambda delete-function --function-name processPaymentFn --endpoint-url $AWS_ENDPOINT || true
aws lambda delete-function --function-name publishFraudEventFn --endpoint-url $AWS_ENDPOINT || true
aws lambda delete-function --function-name finalStatusFn --endpoint-url $AWS_ENDPOINT || true
aws lambda delete-function --function-name sendNotificationFn --endpoint-url $AWS_ENDPOINT || true

sleep 1

# ================================================
# ZIP FUNCTION (INCLUDES node_modules)
# ================================================
zip_lambda () {
  NAME=$1
  FOLDER=$2

  echo "📦 Zipping $NAME..."
  cd $FOLDER
  zip -r ../../artifacts/$NAME.zip .
  cd - >/dev/null
}

# ================================================
# BUILD ZIPs
# ================================================
zip_lambda validatePayment lambdas/validatePayment
zip_lambda processPayment lambdas/processPayment
zip_lambda publishFraudEvent lambdas/publishFraudEvent
zip_lambda finalStatus lambdas/finalStatus
zip_lambda sendNotification lambdas/sendNotification

# ================================================
# CREATE FUNCTIONS
# ================================================
create_lambda () {
  NAME=$1

  echo "⚡ Creating Lambda: $NAME ..."
  aws lambda create-function \
    --function-name ${NAME}Fn \
    --runtime nodejs18.x \
    --handler index.handler \
    --role arn:aws:iam::$ACCOUNT_ID:role/lambda \
    --zip-file fileb://artifacts/$NAME.zip \
    --endpoint-url $AWS_ENDPOINT \
    --region $REGION
}

create_lambda validatePayment
create_lambda processPayment
create_lambda publishFraudEvent
create_lambda finalStatus
create_lambda sendNotification

# ================================================
# CREATE STEP FUNCTION
# ================================================
echo "🔄 Creating Step Function..."

SFN_ARN=$(aws stepfunctions create-state-machine \
  --name PaymentSagaMachine \
  --definition file://stepfn/payment_state_machine.json \
  --role-arn arn:aws:iam::$ACCOUNT_ID:role/stepfn \
  --endpoint-url $AWS_ENDPOINT \
  --output text \
  --query stateMachineArn)

echo "✔ Created Step Function ARN: $SFN_ARN"

# ================================================
# CREATE API GATEWAY
# ================================================
echo "🌐 Creating API Gateway..."

API_ID=$(aws apigateway create-rest-api \
  --name PaymentAPI \
  --endpoint-url $AWS_ENDPOINT \
  --query id \
  --output text)

ROOT_ID=$(aws apigateway get-resources \
  --rest-api-id $API_ID \
  --endpoint-url $AWS_ENDPOINT \
  --query 'items[0].id' \
  --output text)

PAY_ID=$(aws apigateway create-resource \
  --rest-api-id $API_ID \
  --parent-id $ROOT_ID \
  --path-part pay \
  --endpoint-url $AWS_ENDPOINT \
  --query id \
  --output text)

aws apigateway put-method \
  --rest-api-id $API_ID \
  --resource-id $PAY_ID \
  --http-method POST \
  --authorization-type NONE \
  --endpoint-url $AWS_ENDPOINT >/dev/null

aws apigateway put-integration \
  --rest-api-id $API_ID \
  --resource-id $PAY_ID \
  --http-method POST \
  --type AWS \
  --integration-http-method POST \
  --uri arn:aws:apigateway:us-east-1:states:action/StartExecution \
  --request-templates "{\"application/json\": \"{ \\\"stateMachineArn\\\": \\\"$SFN_ARN\\\", \\\"input\\\": \\\"$util.escapeJavaScript($input.body)\\\" }\"}" \
  --passthrough-behavior WHEN_NO_MATCH \
  --endpoint-url $AWS_ENDPOINT >/dev/null

aws apigateway put-method-response \
  --rest-api-id $API_ID \
  --resource-id $PAY_ID \
  --http-method POST \
  --status-code 200 \
  --response-models '{"application/json":"Empty"}' \
  --endpoint-url $AWS_ENDPOINT >/dev/null

aws apigateway put-integration-response \
  --rest-api-id $API_ID \
  --resource-id $PAY_ID \
  --http-method POST \
  --status-code 200 \
  --response-templates '{"application/json": ""}' \
  --endpoint-url $AWS_ENDPOINT >/dev/null

aws apigateway create-deployment \
  --rest-api-id $API_ID \
  --stage-name dev \
  --endpoint-url $AWS_ENDPOINT >/dev/null

echo ""
echo "🎉 Setup Complete!"
echo "👉 Test your Payment Saga using:"
echo ""
echo "curl -X POST \\"
echo "  -H \"Content-Type: application/json\" \\"
echo "  -d '{\"paymentId\":\"123\",\"amount\":500}' \\"
echo "  http://localhost:4566/restapis/$API_ID/dev/_user_request_/pay"
echo ""

