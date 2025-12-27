exports.handler = async (event) => {
    console.log('Input:', event);
    if (!event.amount || event.amount <= 0) {
        return { status: 'FAILED', reason: 'Invalid Amount' };
    }
    return { status: 'VALIDATED' };
};
