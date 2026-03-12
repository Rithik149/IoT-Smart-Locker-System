const mongoose = require('mongoose');
const bcrypt = require('bcryptjs');
const User = require('./models/User');

const MONGODB_URI = 'mongodb://127.0.0.1:27017/smartlocker';

mongoose.connect(MONGODB_URI, {
    useNewUrlParser: true,
    useUnifiedTopology: true
})
.then(async () => {
    console.log('MongoDB Connected for RESET.');
    
    // DELETE existing admin
    const deleted = await User.deleteOne({ username: 'admin' });
    console.log(`Deleted existing admin: ${deleted.deletedCount}`);

    // Create NEW Admin
    const hashedPassword = await bcrypt.hash('admin123', 10); // Standard salt rounds
    const admin = new User({
        username: 'admin',
        password: hashedPassword,
        role: 'admin',
        nfcId: 'ADMIN_NFC_ID_RESEEDED',
        allowedStartTime: '00:00',
        allowedEndTime: '23:59',
        timeCredit: 9999
    });

    await admin.save();
    console.log('Admin user RE-CREATED successfully!');
    console.log('Username: admin');
    console.log('Password: admin123');
    process.exit(0);
})
.catch(err => {
    console.error('Reset Error:', err);
    process.exit(1);
});
