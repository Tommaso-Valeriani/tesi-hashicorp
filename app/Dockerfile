# Immagine di partenza con Apache e PHP
FROM php:8.3-apache

# Installazione dell'estensione PDO per MySQL
RUN docker-php-ext-install pdo_mysql

# Copia dei file pubblici dell'applicazione
COPY login.php index.php /var/www/html/

# Copia del file di connessione fuori dalla cartella pubblica
COPY database.php sessions.php /var/www/

# Evita che vengano mostrati errori di connessione nel browser
RUN mv "$PHP_INI_DIR/php.ini-production" "$PHP_INI_DIR/php.ini"

# Imposta Apache come proprietario dei file
RUN chown -R www-data:www-data /var/www/html /var/www/database.php /var/www/sessions.php

# Porta utilizzata da Apache
EXPOSE 80