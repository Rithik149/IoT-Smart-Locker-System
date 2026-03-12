const mongoose = require('mongoose');
const User = require('./models/User');

const MONGODB_URI = 'mongodb://127.0.0.1:27017/smartlocker';

mongoose.connect(MONGODB_URI, {
    useNewUrlParser: true,
    useUnifiedTopology: true
})
.then(async () => {
    console.log('Connected. Listing Users:');
    const users = await User.find({});
    if (users.length === 0) {
        console.log("No users found!");
    } else {
        users.forEach(u => {
            console.log(`- Username: ${u.username}, Role: ${u.role}, ID: ${u._id}`);
        });
    }
    process.exit(0);
})
.catch(err => {
    console.error(err);
    process.exit(1);
});
