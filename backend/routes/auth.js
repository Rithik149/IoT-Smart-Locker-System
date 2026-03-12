const express = require('express');
const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');
const User = require('../models/User');

const router = express.Router();

router.post('/login', async (req, res) => {
    try {
        const user = await User.findOne({ username: req.body.username });
        if (!user) {
            console.log(`Login Failed: User '${req.body.username}' not found.`);
            return res.status(401).json({ message: 'Auth failed: User not found' });
        }
        const result = await bcrypt.compare(req.body.password, user.password);
        if (!result) {
            console.log(`Login Failed: Incorrect password for '${req.body.username}'.`);
            return res.status(401).json({ message: 'Auth failed: Wrong password' });
        }
        const token = jwt.sign(
            { userId: user._id, username: user.username, role: user.role },
            "secret_this_should_be_longer",
            { expiresIn: "1h" }
        );
        res.status(200).json({
            token: token,
            userId: user._id,
            role: user.role,
            expiresIn: 3600
        });
    } catch (err) {
        res.status(500).json({ error: err });
    }
});

module.exports = router;
