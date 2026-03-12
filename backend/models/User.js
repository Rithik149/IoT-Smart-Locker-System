const mongoose = require('mongoose');

const UserSchema = new mongoose.Schema({
    username: { type: String, required: true, unique: true },
    password: { type: String, required: true },
    role: { type: String, enum: ['admin', 'user'], default: 'user' },
    nfcId: { type: String, default: null }, // UID from the NFC card
    allowedStartTime: { type: String, default: "09:00" }, // HH:mm format
    allowedEndTime: { type: String, default: "17:00" },   // HH:mm format
    originalStartTime: { type: String, default: "09:00" }, // For reset
    originalEndTime: { type: String, default: "17:00" },   // For reset
    extraAccess: [{ 
        startTime: String, 
        endTime: String 
    }], // Array of extra windows from "Give" exchange
    resetAt: { type: Date, default: null }, // When to revert changes
    timeCredit: { type: Number, default: 0 } // Minutes of extra time
});

module.exports = mongoose.model('User', UserSchema);
