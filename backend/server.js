const express = require('express');
const mongoose = require('mongoose');
const cors = require('cors');
const bodyParser = require('body-parser');

const app = express();
const PORT = process.env.PORT || 3000;

// Middleware
app.use(cors());
app.use(bodyParser.json());

// Global Request Logger
app.use((req, res, next) => {
    console.log(`[HTTP] ${req.method} ${req.url}`);
    if (req.method === 'POST' || req.method === 'PUT') {
         console.log(`[HTTP] Body:`, JSON.stringify(req.body));
    }
    next();
});

// MongoDB Connection
// Local MongoDB URI
const MONGODB_URI='mongodb://127.0.0.1:27017/smartlocker'; 

mongoose.connect(MONGODB_URI, {
    useNewUrlParser: true,
    useUnifiedTopology: true
})
.then(() => console.log('MongoDB Connected'))
.catch(err => console.log('MongoDB Connection Error:', err));

// Routes
const authRoutes = require('./routes/auth');
const adminRoutes = require('./routes/admin');
const lockerRoutes = require('./routes/locker'); // Handles user actions too

app.use('/api/auth', authRoutes);
app.use('/api/admin', adminRoutes);
app.use('/api/locker', lockerRoutes);

app.get('/', (req, res) => {
    res.send('Smart Locker Backend Running');
});

app.listen(PORT, () => {
    console.log(`Server running on port ${PORT}`);
    
    // Print local IPs to help connect Flutter/ESP8266
    const os = require('os');
    const interfaces = os.networkInterfaces();
    console.log("\nPossible connection URLs:");
    Object.keys(interfaces).forEach((ifname) => {
        interfaces[ifname].forEach((iface) => {
            if ('IPv4' !== iface.family || iface.internal !== false) {
                return;
            }
            console.log(`  ${ifname}: http://${iface.address}:${PORT}`);
        });
    });

    // --- UDP Service Discovery (Port 3001) ---
    const dgram = require('dgram');
    const udpSocket = dgram.createSocket('udp4');
    const UDP_PORT = 3001;

    udpSocket.on('error', (err) => {
        console.log(`UDP server error:\n${err.stack}`);
        udpSocket.close();
    });

    udpSocket.on('message', (msg, rinfo) => {
        console.log(`UDP got: ${msg} from ${rinfo.address}:${rinfo.port}`);
        if (msg.toString().trim() === 'DISCOVER_SMART_LOCKER') {
            const reply = Buffer.from('SMART_LOCKER_HERE');
            udpSocket.send(reply, rinfo.port, rinfo.address, (err) => {
                if (err) console.error('UDP send error:', err);
                else console.log(`Sent UDP reply to ${rinfo.address}`);
            });
        }
    });

    udpSocket.bind(UDP_PORT, () => {
        console.log(`UDP Discovery Service running on port ${UDP_PORT}`);
    });
});
