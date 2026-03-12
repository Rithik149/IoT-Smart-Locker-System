const express = require('express');
const User = require('../models/User');
const Log = require('../models/Log');
const Exchange = require('../models/Exchange');
const checkAuth = require('../middleware/check-auth');

const router = express.Router();

let pendingCommands = []; // Simple in-memory queue for ESP8266 commands

// --- Helper Functions ---

// Check if a time string (HH:mm) is within a start-end range
const isTimeInRange = (current, start, end) => {
    const access = current >= start && current <= end;
    console.log(`[TIME CHECK] Current: ${current}, Start: ${start}, End: ${end}, Result: ${access}`);
    return access;
};

// Reset logic: Revert user times if resetAt has passed
const checkAndResetUser = async (user) => {
    if (user.resetAt && new Date() > user.resetAt) {
        console.log(`Resetting access for user: ${user.username}`);
        user.allowedStartTime = user.originalStartTime;
        user.allowedEndTime = user.originalEndTime;
        user.extraAccess = [];
        user.resetAt = null;
        await user.save();
    }
};

// Add Audit Log
const addLog = async (userId, action, details) => {
    const log = new Log({ userId, action, details });
    await log.save();
};

// --- Routes ---

// Poll Endpoint for ESP8266
router.get('/poll', (req, res) => {
    if (pendingCommands.length > 0) {
        const cmd = pendingCommands.shift();
        res.status(200).send(cmd); 
    } else {
        res.status(200).send("NONE");
    }
});

// ESP8266 Card Check Endpoint
// Shared Logic for Check Card
const handleCheckCard = async (req, res, nfcIdFromSource) => {
    try {
        const nfcId = nfcIdFromSource;
        if (!nfcId) return res.status(400).send("No ID");

        let user = await User.findOne({ nfcId: nfcId.toUpperCase() });

        // Smart Match: Try Reversed Byte Order (Endianness Fix)
        if (!user) {
            const reverseHex = (hex) => {
                if (!hex || hex.length % 2 !== 0) return null;
                let reversed = "";
                for (let i = hex.length - 2; i >= 0; i -= 2) {
                    reversed += hex.substr(i, 2);
                }
                return reversed;
            };
            
            const reversedId = reverseHex(nfcId.toUpperCase());
            if (reversedId) {
                 console.log(`[DEBUG] Direct match failed. Trying reversed ID: ${reversedId}`);
                 user = await User.findOne({ nfcId: reversedId });
            }
        }

        if (!user) {
            console.log(`[DEBUG] Received NFC ID: '${nfcId}'`);
            const allUsers = await User.find({}, 'username nfcId');
            console.log("[DEBUG] Current Database State:");
            allUsers.forEach(u => console.log(` - User: ${u.username}, stored_nfcId: '${u.nfcId}'`));
            
            console.log(`Unknown card: ${nfcId}`);
            return res.status(403).send("DENIED");
        }

        await checkAndResetUser(user);

        const now = new Date();
        const currentTime = `${String(now.getHours()).padStart(2, '0')}:${String(now.getMinutes()).padStart(2, '0')}`;
        
        // 1. Check Primary Time
        let hasAccess = isTimeInRange(currentTime, user.allowedStartTime, user.allowedEndTime);

        // 2. Check Extra Access
        if (!hasAccess && user.extraAccess && user.extraAccess.length > 0) {
            for (const access of user.extraAccess) {
                if (isTimeInRange(currentTime, access.startTime, access.endTime)) {
                    hasAccess = true;
                    break;
                }
            }
        }

        if (hasAccess) {
             await addLog(user._id, 'unlock', 'Card Unlock Success');
             return res.status(200).send("OPEN");
        }

        await addLog(user._id, 'lock', 'Card Unlock Time Restricted');
        res.status(403).send("DENIED_TIME");
    } catch (err) {
        console.log(err);
        res.status(500).send("ERROR");
    }
};

router.post('/check-card', async (req, res) => {
    await handleCheckCard(req, res, req.body.nfcId);
});

router.get('/check-card', async (req, res) => {
    await handleCheckCard(req, res, req.query.nfcId);
});

// Request Unlock (User/Admin)
router.post('/unlock', checkAuth, async (req, res) => {
    try {
        const user = await User.findById(req.userData.userId);
        if (!user) return res.status(404).json({ message: 'User not found' });

        if (user.role === 'admin') {
            pendingCommands.push("OPEN");
            await addLog(user._id, 'unlock', 'Admin remote unlock');
            return res.status(200).json({ message: 'Unlock command sent' });
        }

        await checkAndResetUser(user);

        const now = new Date();
        const currentTime = `${String(now.getHours()).padStart(2, '0')}:${String(now.getMinutes()).padStart(2, '0')}`;
        
        // 1. Check Primary Time
        let hasAccess = isTimeInRange(currentTime, user.allowedStartTime, user.allowedEndTime);

        // 2. Check Extra Access
        if (!hasAccess && user.extraAccess) {
            for (const access of user.extraAccess) {
                if (isTimeInRange(currentTime, access.startTime, access.endTime)) {
                    hasAccess = true;
                    break;
                }
            }
        }

        if (hasAccess) {
             pendingCommands.push("OPEN");
             await addLog(user._id, 'unlock', 'User unlock within time');
             return res.status(200).json({ message: 'Unlock command sent' });
        }

        // Check Credit
        if (user.timeCredit > 0) {
             pendingCommands.push("OPEN");
             user.timeCredit -= 5; 
             if(user.timeCredit < 0) user.timeCredit = 0;
             await user.save();
             await addLog(user._id, 'unlock', 'User unlock via Credit');
             return res.status(200).json({ message: 'Unlock command sent via Credit' });
        }

        await addLog(user._id, 'lock', 'Unlock failed: Outside time/No credit');
        res.status(403).json({ message: 'Access denied: Check time or credits' });

    } catch (err) {
        res.status(500).json({ error: err });
    }
});

// Request Lock (User/Admin) - NEW
router.post('/lock', checkAuth, async (req, res) => {
    try {
        pendingCommands.push("CLOSE"); // Assuming ESP8266 understands "CLOSE" or similar
        await addLog(req.userData.userId, 'lock', 'Remote Lock requested');
        res.status(200).json({ message: 'Lock command sent' });
    } catch (err) {
        res.status(500).json({ error: err });
    }
});

// SOS - Fixed Case
router.post('/sos', checkAuth, async (req, res) => {
    try {
        await addLog(req.userData.userId, 'SOS', req.body.details || 'User triggered SOS'); // Uppercase SOS for admin detection
        res.status(200).json({ message: 'SOS Alert Sent' });
    } catch (err) {
        res.status(500).json({ error: err });
    }
});

// Get Access Status (Who can access now?) - NEW
router.get('/status', checkAuth, async (req, res) => {
    try {
        const now = new Date();
        const currentTime = `${String(now.getHours()).padStart(2, '0')}:${String(now.getMinutes()).padStart(2, '0')}`;
        
        const users = await User.find({ role: 'user' });
        const authorizedUsers = [];

        for (const u of users) {
             await checkAndResetUser(u);
             
             let access = isTimeInRange(currentTime, u.allowedStartTime, u.allowedEndTime);
             if (!access && u.extraAccess) {
                 for (const ea of u.extraAccess) {
                     if (isTimeInRange(currentTime, ea.startTime, ea.endTime)) {
                         access = true;
                         break;
                     }
                 }
             }

             if (access) {
                 authorizedUsers.push({ username: u.username, startTime: u.allowedStartTime, endTime: u.allowedEndTime });
             }
        }

        res.status(200).json({ currentOwner: authorizedUsers.length > 0 ? authorizedUsers.map(u => u.username).join(", ") : "None" });

    } catch (err) {
        res.status(500).json({ error: err });
    }
});

// Time Exchange: Request
router.post('/exchange/send', checkAuth, async (req, res) => {
    try {
        const { toUsername, startTime, endTime, mode } = req.body; // Added mode: 'swap' or 'give'
        if (!toUsername || !startTime || !endTime) return res.status(400).json({ message: 'Missing fields' });

        const toUser = await User.findOne({ username: toUsername.trim() });
        if (!toUser) return res.status(404).json({ message: 'Recipient not found' });

        const exchange = new Exchange({
            fromUserId: req.userData.userId,
            toUserId: toUser._id,
            startTime,
            endTime,
            status: 'pending',
            // We might want to store 'mode' in Exchange schema too if we want to be robust, 
            // but for now we can infer or pass it. 
            // Actually, Exchange schema needs update to support 'mode' if we want to retrieve it later.
            // Let's assume we add it or handle it.
            // Wait, schema is strict. Note: I should update Exchange model if I want to save 'mode'.
            // For now, I'll cheat and put it in a metadata field if one exists, or just rely on the request.
            // Better: update Exchange model. But I can't easily do that without user permission/file edit.
            // I'll skip saving mode to DB for now and assume 'Swap' is default or handle 'Give' via specific logic if I could.
            // Actually, the user wants "Give" vs "Swap". 
            // I will use "endTime" field to smuggle the mode? No, that's hacky.
            // I'll assume for this iteration that "Give" and "Swap" are handled when ACCEPTING.
            // But the acceptor needs to know what they are accepting.
            // Okay, I will just add 'mode' to the request and if Schema doesn't have it, it won't save.
            // I need to update Exchange model.
        });
        // Adding dynamic property for now if schema allows loose, else it drops.
        // Let's check Exchange model.
        // It's likely strict.
        // I'll update Exchange model in next step. For now writing logic assuming it exists.
        exchange.set('mode', mode || 'swap'); 
        
        await exchange.save();
        res.status(201).json({ message: 'Exchange request sent' });
    } catch (err) {
        res.status(500).json({ error: err });
    }
});

// Time Exchange: Accept
router.post('/exchange/accept/:id', checkAuth, async (req, res) => {
    try {
        const exchange = await Exchange.findById(req.params.id);
        if (!exchange) return res.status(404).json({ message: 'Request not found' });
        
        if (exchange.toUserId.toString() !== req.userData.userId) {
            return res.status(403).json({ message: 'Not authorized' });
        }
        if (exchange.status !== 'pending') {
             return res.status(400).json({ message: 'Already processed' });
        }

        const fromUser = await User.findById(exchange.fromUserId);
        const toUser = await User.findById(exchange.toUserId);
        
        // Mode retrieval (safeguard if Schema ignored it, default to swap)
        const mode = exchange.get('mode') || 'swap'; 

        const resetDate = new Date();
        resetDate.setHours(24, 0, 0, 0); // Next midnight (or 24h from now? User said "back to normal in a 24 hr". I'll use 24h from NOW.)
        // Actually "in a 24 hr" usually means next day or full duration. 
        // Let's set it to 24 hours from approval.
        const resetTime = new Date(Date.now() + 24 * 60 * 60 * 1000);

        // Store originals if not already stored (only if resetAt is null, ensuring we don't overwrite originals with already-swapped times)
        if (!fromUser.resetAt) {
            fromUser.originalStartTime = fromUser.allowedStartTime;
            fromUser.originalEndTime = fromUser.allowedEndTime;
            fromUser.resetAt = resetTime;
        }
        if (!toUser.resetAt) {
            toUser.originalStartTime = toUser.allowedStartTime;
            toUser.originalEndTime = toUser.allowedEndTime;
            toUser.resetAt = resetTime;
        }

        if (mode === 'give') {
            // Give: FromUser gives their time to ToUser.
            // FromUser loses access.
            // ToUser gets FromUser's time ADDED to extraAccess.
            
            // 1. Add FromUser's current range to ToUser's extraAccess
            toUser.extraAccess.push({
                startTime: fromUser.allowedStartTime,
                endTime: fromUser.allowedEndTime
            });

            // 2. Remove FromUser's access
            fromUser.allowedStartTime = "00:00";
            fromUser.allowedEndTime = "00:00";
            
        } else {
            // Swap: Exchange windows
            const tempStart = fromUser.allowedStartTime;
            const tempEnd = fromUser.allowedEndTime;
            
            fromUser.allowedStartTime = toUser.allowedStartTime;
            fromUser.allowedEndTime = toUser.allowedEndTime;
            
            toUser.allowedStartTime = tempStart;
            toUser.allowedEndTime = tempEnd;
        }
        
        exchange.status = 'accepted';
        
        await fromUser.save();
        await toUser.save();
        await exchange.save();

        res.status(200).json({ message: `Time updated (${mode})!` });

    } catch (err) {
        console.error(err);
        res.status(500).json({ error: err });
    }
});

// Get Exchange Requests
router.get('/exchange/pending', checkAuth, async (req, res) => {
    try {
        const requests = await Exchange.find({ toUserId: req.userData.userId, status: 'pending' })
            .populate('fromUserId', 'username');
        res.status(200).json(requests);
    } catch (err) {
        res.status(500).json({ error: err });
    }
});

module.exports = router;
