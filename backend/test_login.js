const axios = require('axios');

async function testLogin() {
    try {
        console.log("Attempting login to http://192.168.1.49:3000/api/auth/login...");
        const response = await axios.post('http://192.168.1.49:3000/api/auth/login', {
            username: 'admin',
            password: 'admin123'
        });
        console.log("Login SUCCESS!");
        console.log("Token:", response.data.token);
    } catch (error) {
        if (error.response) {
            console.log("Login FAILED (Server responded):", error.response.status, error.response.data);
        } else {
            console.log("Login FAILED (Network/Other):", error.message);
        }
    }
}

testLogin();
