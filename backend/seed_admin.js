const mongoose = require('mongoose');
const bcrypt = require('bcryptjs');
const User = require('./models/User');

const MONGODB_URI = 'mongodb://127.0.0.1:27017/smartlocker';

mongoose.connect(MONGODB_URI, {
    useNewUrlParser: true,
    useUnifiedTopology: true
})
.then(async () => {
    console.log('MongoDB Connected for Seeding');
    
    // Check if admin exists
    const existingAdmin = await User.findOne({ username: 'admin' });
    if (existingAdmin) {
        console.log('Admin user already exists.');
        process.exit(0);
    }

    // Hash password
    const hashedPassword = await bcrypt.hash('admin123', 12);

    // Create Admin
    const admin = new User({
        username: 'admin',
        password: hashedPassword,
        role: 'admin',
        nfcId: 'ADMIN_NFC_ID_1', // Dummy NFC ID
        allowedStartTime: '00:00',
        allowedEndTime: '23:59',
        timeCredit: 9999
    });

    await admin.save();
    console.log('Admin user created successfully!');
    console.log('Username: admin');
    console.log('Password: admin123');
    process.exit(0);
})
.catch(err => {
    console.error('Seeding Error:', err);
    process.exit(1);
});
