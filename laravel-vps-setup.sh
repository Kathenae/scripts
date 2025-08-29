#!/bin/bash
# Laravel Production Setup Script
# Usage: sudo bash setup_laravel.sh your_domain.com

set -e

DOMAIN=$1
APP_DIR="/var/www/$DOMAIN"
PHP_VERSION="8.2"  # adjust if needed

if [ -z "$DOMAIN" ]; then
    echo "Usage: $0 your_domain.com"
    exit 1
fi

echo "Updating packages..."
apt update && apt upgrade -y

echo "Installing required packages..."
apt install -y nginx mysql-server php$PHP_VERSION php$PHP_VERSION-fpm php$PHP_VERSION-mysql php$PHP_VERSION-xml php$PHP_VERSION-mbstring php$PHP_VERSION-curl php$PHP_VERSION-bcmath unzip curl git supervisor composer

echo "Creating app directory..."
mkdir -p $APP_DIR
chown -R $USER:$USER $APP_DIR

echo "Cloning Laravel project..."
git clone https://github.com/your/repo.git $APP_DIR  # replace with your repo
cd $APP_DIR
composer install --no-dev --optimize-autoloader

echo "Setting permissions..."
chown -R www-data:www-data $APP_DIR
chmod -R 775 $APP_DIR/storage $APP_DIR/bootstrap/cache

echo "Copying .env..."
cp .env.example .env
php artisan key:generate

echo "Setting up Nginx..."
cat > /etc/nginx/sites-available/$DOMAIN <<EOL
server {
    listen 80;
    server_name $DOMAIN;

    root $APP_DIR/public;

    index index.php index.html;

    location / {
        try_files \$uri \$uri/ /index.php?\$query_string;
    }

    location ~ \.php\$ {
        include snippets/fastcgi-php.conf;
        fastcgi_pass unix:/run/php/php$PHP_VERSION-fpm.sock;
        fastcgi_param SCRIPT_FILENAME \$document_root\$fastcgi_script_name;
        include fastcgi_params;
    }

    location ~ /\.ht {
        deny all;
    }
}
EOL

ln -s /etc/nginx/sites-available/$DOMAIN /etc/nginx/sites-enabled/
nginx -t
systemctl reload nginx

echo "Setting up MySQL database..."
read -p "Enter DB name: " DB_NAME
read -p "Enter DB user: " DB_USER
read -s -p "Enter DB password: " DB_PASS
echo

mysql -e "CREATE DATABASE $DB_NAME CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;"
mysql -e "CREATE USER '$DB_USER'@'localhost' IDENTIFIED BY '$DB_PASS';"
mysql -e "GRANT ALL PRIVILEGES ON $DB_NAME.* TO '$DB_USER'@'localhost';"
mysql -e "FLUSH PRIVILEGES;"

# Update .env with DB credentials
sed -i "s/DB_DATABASE=laravel/DB_DATABASE=$DB_NAME/" .env
sed -i "s/DB_USERNAME=root/DB_USERNAME=$DB_USER/" .env
sed -i "s/DB_PASSWORD=/DB_PASSWORD=$DB_PASS/" .env

echo "Running migrations and caching..."
php artisan migrate --force
php artisan config:cache
php artisan route:cache
php artisan view:cache

echo "Laravel setup complete!"
