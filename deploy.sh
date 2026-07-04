#!/bin/bash
# ================================================================
# EC2 Deployment Script — React (Frontend) + Node.js (Backend)
# PM2 + Nginx + SSL (Let's Encrypt)
# ================================================================
# FOR: Amazon Linux 2 (uses yum, ec2-user, amazon-linux-extras)
# ================================================================
# USAGE:
#   1. SSH into your EC2 instance
#   2. Upload/clone your project to EC2
#   3. Run: chmod +x deploy.sh && ./deploy.sh
# ================================================================

set -e  # Exit on any error

# ========================================
# CONFIGURATION — CHANGE THESE VALUES!
# ========================================
DOMAIN="yourdomain.com"              # ← Your actual domain (e.g., mysite.com)
EMAIL="your-email@gmail.com"         # ← Your email for Let's Encrypt
PROJECT_DIR="/home/ec2-user/react-mywebsitee-main"  # ← Project path on EC2

echo "============================================"
echo "🚀 Starting EC2 Deployment (Amazon Linux 2)"
echo "   Domain: $DOMAIN"
echo "   Project: $PROJECT_DIR"
echo "============================================"

# ========================================
# STEP 1: System Update & Install Dependencies
# ========================================
echo ""
echo "📦 Step 1: Updating system and installing dependencies..."
sudo yum update -y
sudo yum install -y curl git gcc-c++ make

# ========================================
# STEP 2: Install Node.js (v20 LTS via NodeSource)
# ========================================
echo ""
echo "📦 Step 2: Installing Node.js v20..."
if ! command -v node &> /dev/null; then
    curl -fsSL https://rpm.nodesource.com/setup_20.x | sudo bash -
    sudo yum install -y nodejs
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
sudo env PATH=$PATH:/usr/bin pm2 startup systemd -u ec2-user --hp /home/ec2-user
pm2 save

echo "   PM2 Status:"
pm2 list

# ========================================
# STEP 6: Install & Configure Nginx
# ========================================
echo ""
echo "🌐 Step 6: Installing & Configuring Nginx..."

# Install Nginx via amazon-linux-extras
sudo amazon-linux-extras install nginx1 -y

# Create Nginx config for your domain
sudo tee /etc/nginx/conf.d/$DOMAIN.conf > /dev/null <<NGINX_EOF
# HTTP Server (will be updated by certbot for HTTPS)
server {
    listen 80;
    listen [::]:80;
    server_name $DOMAIN www.$DOMAIN;

    # Let's Encrypt challenge
    location /.well-known/acme-challenge/ {
        root /usr/share/nginx/html;
    }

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

# Remove default server block to avoid conflicts
sudo sed -i '/^[[:space:]]*server {/,/^[[:space:]]*}/d' /etc/nginx/nginx.conf 2>/dev/null || true

# Test and start Nginx
sudo nginx -t
sudo systemctl start nginx
sudo systemctl enable nginx

echo "   ✅ Nginx configured and running"

# ========================================
# STEP 7: Install Certbot & Get SSL Certificate
# ========================================
echo ""
echo "🔒 Step 7: Installing Certbot & obtaining SSL Certificate..."
echo "   Make sure your domain DNS A record points to this EC2 IP!"
echo ""

# Install EPEL repo (needed for certbot on Amazon Linux 2)
sudo amazon-linux-extras install epel -y

# Install certbot and nginx plugin
sudo yum install -y certbot python2-certbot-nginx

# Obtain SSL certificate
sudo certbot --nginx -d $DOMAIN -d www.$DOMAIN \
    --non-interactive --agree-tos --email $EMAIL --redirect

echo "   ✅ SSL Certificate installed"

# Setup auto-renewal via cron (Amazon Linux 2 uses crond, not certbot.timer)
echo "0 0,12 * * * root certbot renew --quiet --no-self-upgrade" | sudo tee /etc/cron.d/certbot-renew > /dev/null

echo "   ✅ SSL auto-renewal configured (runs twice daily)"

# ========================================
# STEP 8: Open Firewall Ports (iptables)
# ========================================
echo ""
echo "🔥 Step 8: Configuring firewall (iptables)..."

# Amazon Linux 2 uses iptables (not UFW)
# Allow HTTP & HTTPS (SSH is already open by default)
sudo iptables -A INPUT -p tcp --dport 80 -j ACCEPT 2>/dev/null || true
sudo iptables -A INPUT -p tcp --dport 443 -j ACCEPT 2>/dev/null || true

# Save iptables rules to persist across reboots
sudo service iptables save 2>/dev/null || true

echo "   ✅ Firewall configured"
echo ""
echo "   ⚠️  IMPORTANT: Also ensure your EC2 Security Group allows:"
echo "      - Port 22  (SSH)"
echo "      - Port 80  (HTTP)"
echo "      - Port 443 (HTTPS)"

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
echo "  sudo nginx -t                          — Test config"
echo "  sudo systemctl restart nginx           — Restart Nginx"
echo "  sudo tail -f /var/log/nginx/error.log  — View errors"
echo ""
echo "SSL Renewal:"
echo "  sudo certbot renew --dry-run   — Test renewal"
echo "============================================"
