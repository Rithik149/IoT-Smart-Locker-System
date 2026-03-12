const mongoose = require('mongoose');

const LogSchema = new mongoose.Schema({
    timestamp: { type: Date, default: Date.now },
    userId: { type: mongoose.Schema.Types.ObjectId, ref: 'User' },
    action: { type: String, required: true }, // 'unlock', 'lock', 'sos', 'admin_override'
    details: { type: String }
});

module.exports = mongoose.model('Log', LogSchema);
