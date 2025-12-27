const AWS = require("aws-sdk");

AWS.config.update({
    region: "us-east-1",
    endpoint: "http://localstack:4566"
});

const db = new AWS.DynamoDB.DocumentClient();

exports.handler = async (event) => {
    await db.put({
        TableName: 'PaymentRecords',
        Item: {
            paymentId: event.paymentId,
            amount: event.amount,
            status: 'PROCESSED'
        }
    }).promise();

    return { status: 'PROCESSED' };
};

