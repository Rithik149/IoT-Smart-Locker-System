const jwt = require('jsonwebtoken');

module.exports = (req, res, next) => {
    try {
        const token = req.headers.authorization.split(" ")[1];
        const decodedToken = jwt.verify(token, "secret_this_should_be_longer"); // Use env var in production
        req.userData = { userId: decodedToken.userId, username: decodedToken.username, role: decodedToken.role };
        next();
    } catch (error) {
        res.status(401).json({ message: "Auth failed!" });
    }
};
