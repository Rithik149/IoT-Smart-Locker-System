const express = require('express');
const bcrypt = require('bcryptjs');
const User = require('../models/User');
const Log = require('../models/Log');
const checkAuth = require('../middleware/check-auth');

const router = express.Router();

// Create User (Admin Only)
router.post('/users', checkAuth, async (req, res) => {
    if (req.userData.role !== 'admin') {
        return res.status(403).json({ message: 'Not authorized' });
    }
    try {
        const hashedPassword = await bcrypt.hash(req.body.password, 10);
        const user = new User({
            username: req.body.username,
            password: hashedPassword,
            role: req.body.role || 'user',
            nfcId: req.body.nfcId,
            allowedStartTime: req.body.allowedStartTime,
            allowedEndTime: req.body.allowedEndTime
        });
        await user.save();
        res.status(201).json({ message: 'User created' });
    } catch (err) {
        res.status(500).json({ error: err });
    }
});

// Get All Users (Admin Only)
router.get('/users', checkAuth, async (req, res) => {
     if (req.userData.role !== 'admin') {
        return res.status(403).json({ message: 'Not authorized' });
    }
    try {
        const users = await User.find().select('-password');
        res.status(200).json(users);
    } catch (err) {
        res.status(500).json({ error: err });
    }
});

// Update User (Admin Only - e.g. for NFC Write or Time update)
router.put('/users/:id', checkAuth, async (req, res) => {
    if (req.userData.role !== 'admin') {
        return res.status(403).json({ message: 'Not authorized' });
    }
    try {
        // Only update fields provided in body
        console.log(`[DEBUG] Updating User ${req.params.id} with data:`, req.body);
        await User.findByIdAndUpdate(req.params.id, req.body);
        res.status(200).json({ message: 'User updated' });
    } catch (err) {
        res.status(500).json({ error: err });
    }
});

// Delete User (Admin Only)
router.delete('/users/:id', checkAuth, async (req, res) => {
    if (req.userData.role !== 'admin') {
        return res.status(403).json({ message: 'Not authorized' });
    }
    try {
        await User.findByIdAndDelete(req.params.id);
        res.status(200).json({ message: 'User deleted' });
    } catch (err) {
        res.status(500).json({ error: err });
    }
});

// Get Logs (Admin Only)
router.get('/logs', checkAuth, async (req, res) => {
    if (req.userData.role !== 'admin') {
        return res.status(403).json({ message: 'Not authorized' });
    }
    try {
        const logs = await Log.find().populate('userId', 'username').sort({ timestamp: -1 });
        res.status(200).json(logs);
    } catch (err) {
        res.status(500).json({ error: err });
    }
});

module.exports = router;
