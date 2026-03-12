const mongoose = require('mongoose');

const ExchangeSchema = new mongoose.Schema({
    fromUserId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
    toUserId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
    startTime: { type: String, required: true }, // HH:mm
    endTime: { type: String, required: true },   // HH:mm
    status: { type: String, enum: ['pending', 'accepted', 'rejected'], default: 'pending' },
    mode: { type: String, enum: ['swap', 'give'], default: 'swap' },
    createdAt: { type: Date, default: Date.now }
});

module.exports = mongoose.model('Exchange', ExchangeSchema);
