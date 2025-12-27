const { Kafka } = require('kafkajs');
exports.handler = async (event) => {
 const kafka=new Kafka({ brokers:['redpanda:9092'] });
 const producer=kafka.producer();
 await producer.connect();
 await producer.send({ topic:'fraud-events', messages:[{value:JSON.stringify(event)}]});
 await producer.disconnect();
 return { status:'PUBLISHED_TO_KAFKA'};
};