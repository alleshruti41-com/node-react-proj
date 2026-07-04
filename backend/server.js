const express = require("express");
const cors = require("cors");

const app = express();

// Use environment variable for port (PM2 ecosystem config will set this)
const PORT = process.env.PORT || 5000;

// CORS — allow your custom domain frontend
const allowedOrigins = [
  "http://localhost:3000",
  "http://localhost:5173",
  process.env.FRONTEND_URL || "https://yourdomain.com",
];

app.use(
  cors({
    origin: function (origin, callback) {
      // Allow requests with no origin (mobile apps, curl, etc.)
      if (!origin) return callback(null, true);
      if (allowedOrigins.indexOf(origin) !== -1) {
        return callback(null, true);
      }
      return callback(new Error("Not allowed by CORS"));
    },
    credentials: true,
  })
);

app.use(express.json());

// Health check endpoint (useful for Nginx and monitoring)
app.get("/health", (req, res) => {
  res.status(200).json({ status: "ok", uptime: process.uptime() });
});

// Root route
app.get("/", (req, res) => {
  res.send("Backend is running successfully!");
});

// Sample API route
app.get("/api", (req, res) => {
  res.json({
    message: "Hello from Node Backend",
    timestamp: new Date().toISOString(),
  });
});

// 404 handler
app.use((req, res) => {
  res.status(404).json({ error: "Route not found" });
});

// Global error handler
app.use((err, req, res, next) => {
  console.error("Server Error:", err.message);
  res.status(500).json({ error: "Internal Server Error" });
});

app.listen(PORT, "0.0.0.0", () => {
  console.log(`✅ Backend server running on http://0.0.0.0:${PORT}`);
});