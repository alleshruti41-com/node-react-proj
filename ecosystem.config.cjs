// PM2 Ecosystem Configuration File
// This file tells PM2 how to run both frontend and backend
// Usage: pm2 start ecosystem.config.cjs

module.exports = {
  apps: [
    {
      name: "backend-api",
      cwd: "./backend",
      script: "server.js",
      instances: 1,
      autorestart: true,
      watch: false,
      max_memory_restart: "500M",
      env: {
        NODE_ENV: "production",
        PORT: 5000,
        FRONTEND_URL: "https://yourdomain.com", // ← CHANGE THIS to your actual domain
      },
      error_file: "./logs/backend-error.log",
      out_file: "./logs/backend-out.log",
      log_date_format: "YYYY-MM-DD HH:mm:ss Z",
      merge_logs: true,
    },
    {
      name: "frontend-app",
      cwd: "./react-mywebsitee-main",
      script: "server.js",
      instances: 1,
      autorestart: true,
      watch: false,
      max_memory_restart: "500M",
      env: {
        NODE_ENV: "production",
        PORT: 3000,
      },
      error_file: "./logs/frontend-error.log",
      out_file: "./logs/frontend-out.log",
      log_date_format: "YYYY-MM-DD HH:mm:ss Z",
      merge_logs: true,
    },
  ],
};
