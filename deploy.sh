#!/bin/bash
# ================================================================
# EC2 Deployment Script — React (Frontend) + Node.js (Backend)
# PM2 + Nginx + SSL (Let's Encrypt)
# ================================================================
# USAGE:
#   1. SSH into your EC2 instance
#   2. Upload your project to EC2 (see guide below)
#   3. Run: chmod +x deploy.sh && ./deploy.sh
# ================================================================

set -e  # Exit on any error

# ========================================
# CONFIGURATION — CHANGE THESE VALUES!
# ========================================
DOMAIN="yourdomain.com"              # ← Your actual domain (e.g., mysite.com)
EMAIL="your-email@gmail.com"         # ← Your email for Let's Encrypt
PROJECT_DIR="/home/ubuntu/react-mywebsitee-main"  # ← Project path on EC2

echo "============================================"
echo "🚀 Starting EC2 Deployment"
echo "   Domain: $DOMAIN"
echo "   Project: $PROJECT_DIR"
echo "============================================"

# ========================================
# STEP 1: System Update & Install Dependencies
# ========================================
echo ""
echo "📦 Step 1: Updating system and installing dependencies..."
sudo apt update && sudo apt upgrade -y
sudo apt install -y curl git nginx certbot python3-certbot-nginx

# ========================================
# STEP 2: Install Node.js (v20 LTS via NodeSource)
# ========================================
echo ""
echo "📦 Step 2: Installing Node.js v20..."
if ! command -v node &> /dev/null; then
    curl -fsSL https://deb.nodesource.com/setup_20.x | sudo -E bash -
    sudo apt install -y nodejs
fi
echo "   Node version: $(node -v)"
echo "   NPM version: $(npm -v)"

# ========================================
# STEP 3: Install PM2 Globally
# ========================================
echo ""
echo "📦 Step 3: Installing PM2..."
sudo npm install -g pm2

# ========================================
# STEP 4: Setup Project
# ========================================
echo ""
echo "📦 Step 4: Setting up project..."
cd "$PROJECT_DIR"

# Create logs directory
mkdir -p logs

# Install backend dependencies
echo "   Installing backend dependencies..."
cd "$PROJECT_DIR/backend"
npm install --production

# Install frontend dependencies & build
echo "   Installing frontend dependencies..."
cd "$PROJECT_DIR/react-mywebsitee-main"
npm install
echo "   Building React app..."
npm run build

# ========================================
# STEP 5: Start apps with PM2
# ========================================
echo ""
echo "🔄 Step 5: Starting apps with PM2..."
cd "$PROJECT_DIR"

# Stop any existing PM2 processes
pm2 delete all 2>/dev/null || true

# Start both apps using ecosystem config
pm2 start ecosystem.config.cjs

# Save PM2 process list (auto-restart on reboot)
pm2 save

# Setup PM2 startup script (auto-start on system boot)
sudo env PATH=$PATH:/usr/bin pm2 startup systemd -u ubuntu --hp /home/ubuntu
pm2 save

echo "   PM2 Status:"
pm2 list

# ========================================
# STEP 6: Configure Nginx
# ========================================
echo ""
echo "🌐 Step 6: Configuring Nginx..."

# Create Nginx config for your domain
sudo tee /etc/nginx/sites-available/$DOMAIN > /dev/null <<NGINX_EOF
# HTTP → HTTPS Redirect
server {
    listen 80;
    listen [::]:80;
    server_name $DOMAIN www.$DOMAIN;

    location /.well-known/acme-challenge/ {
        root /var/www/html;
    }

    location / {
        return 301 https://\$host\$request_uri;
    }
}

# Main HTTPS Server (will be updated by certbot)
server {
    listen 80;
    server_name $DOMAIN www.$DOMAIN;

    # Security Headers
    add_header X-Frame-Options "SAMEORIGIN" always;
    add_header X-Content-Type-Options "nosniff" always;
    add_header X-XSS-Protection "1; mode=block" always;

    # Gzip Compression
    gzip on;
    gzip_vary on;
    gzip_proxied any;
    gzip_comp_level 6;
    gzip_types text/plain text/css application/json application/javascript text/xml application/xml text/javascript image/svg+xml;

    # Backend API → Port 5000
    location /api/ {
        proxy_pass http://127.0.0.1:5000;
        proxy_http_version 1.1;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection 'upgrade';
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_cache_bypass \$http_upgrade;
        proxy_read_timeout 90s;
    }

    # Health check
    location /health {
        proxy_pass http://127.0.0.1:5000;
        proxy_http_version 1.1;
        proxy_set_header Host \$host;
    }

    # Frontend → Port 3000
    location / {
        proxy_pass http://127.0.0.1:3000;
        proxy_http_version 1.1;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection 'upgrade';
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_cache_bypass \$http_upgrade;
    }

    # Static Asset Caching
    location ~* \.(js|css|png|jpg|jpeg|gif|ico|svg|woff|woff2|ttf|eot)$ {
        proxy_pass http://127.0.0.1:3000;
        proxy_http_version 1.1;
        proxy_set_header Host \$host;
        expires 1y;
        add_header Cache-Control "public, immutable";
        access_log off;
    }
}
NGINX_EOF

# Enable the site
sudo ln -sf /etc/nginx/sites-available/$DOMAIN /etc/nginx/sites-enabled/
sudo rm -f /etc/nginx/sites-enabled/default

# Test and restart Nginx
sudo nginx -t
sudo systemctl restart nginx
sudo systemctl enable nginx

echo "   ✅ Nginx configured and running"

# ========================================
# STEP 7: SSL Certificate (Let's Encrypt)
# ========================================
echo ""
echo "🔒 Step 7: Obtaining SSL Certificate..."
echo "   Make sure your domain DNS A record points to this EC2 IP!"
echo ""

sudo certbot --nginx -d $DOMAIN -d www.$DOMAIN --non-interactive --agree-tos --email $EMAIL --redirect

echo "   ✅ SSL Certificate installed"

# Setup auto-renewal
sudo systemctl enable certbot.timer
sudo systemctl start certbot.timer

# ========================================
# STEP 8: Configure Firewall (UFW)
# ========================================
echo ""
echo "🔥 Step 8: Configuring firewall..."
sudo ufw allow OpenSSH
sudo ufw allow 'Nginx Full'
sudo ufw --force enable

echo ""
echo "============================================"
echo "🎉 DEPLOYMENT COMPLETE!"
echo "============================================"
echo ""
echo "Your apps are running:"
echo "  🌐 Frontend: https://$DOMAIN (port 3000 via Nginx)"
echo "  🔧 Backend:  https://$DOMAIN/api (port 5000 via Nginx)"
echo "  ❤️  Health:   https://$DOMAIN/health"
echo ""
echo "Useful PM2 Commands:"
echo "  pm2 list              — Show all running apps"
echo "  pm2 logs              — View all logs"
echo "  pm2 logs backend-api  — View backend logs only"
echo "  pm2 logs frontend-app — View frontend logs only"
echo "  pm2 restart all       — Restart all apps"
echo "  pm2 monit             — Real-time monitoring"
echo ""
echo "Useful Nginx Commands:"
echo "  sudo nginx -t                  — Test config"
echo "  sudo systemctl restart nginx   — Restart Nginx"
echo "  sudo tail -f /var/log/nginx/error.log — View errors"
echo ""
echo "SSL Renewal (auto via certbot timer):"
echo "  sudo certbot renew --dry-run   — Test renewal"
echo "============================================"
