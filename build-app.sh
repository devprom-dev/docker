#!/bin/bash
cat << _EOF_ > Dockerfile
FROM debian:bookworm
MAINTAINER Evgeny Savitsky <evgeny.savitsky@devprom.ru>

#
ENV CROSS_COMPILE=/usr/bin/
ENV DEBIAN_FRONTEND noninteractive

# external deps
RUN apt-get -y update && apt-get -y upgrade && apt-get -y install apt-transport-https lsb-release ca-certificates wget apt-utils gnupg-utils && \
  wget -O /etc/apt/trusted.gpg.d/php.gpg https://packages.sury.org/php/apt.gpg && \
  echo "deb https://packages.sury.org/php/ bookworm main" | tee /etc/apt/sources.list.d/php.list
  
RUN echo "deb https://apt.postgresql.org/pub/repos/apt/ bookworm-pgdg main" > /etc/apt/sources.list.d/postgresql.list && \
  wget --quiet -O - https://www.postgresql.org/media/keys/ACCC4CF8.asc | apt-key add - && \
  apt-get -y update && apt-get -y install postgresql-client-16

# required packages
RUN apt-get -y update && apt-get -y install cron apache2 default-mysql-client \
  php7.4 php7.4-mysql php7.4-pgsql libapache2-mod-php7.4 php7.4-gd php7.4-common php7.4-bcmath \
  php7.4-mysqli php7.4-curl php7.4-imap php7.4-ldap php7.4-xml php7.4-mbstring php7.4-zip php7.4-imagick php7.4-redis \
  zip unzip git tzdata poppler-utils rsyslog default-jre libreoffice-common libreoffice-writer \
  libreoffice-java-common vim postfix sasl2-bin libapache2-mod-auth-gssapi

RUN a2enmod rewrite deflate filter setenvif headers ldap ssl proxy proxy_http authnz_ldap authn_anon session session_cookie request auth_form session_crypto vhost_alias

RUN postconf -e "mydestination = localhost" && \
  postconf -e "myhostname = devprom.local" && \
  postconf -e "smtpd_sasl_auth_enable=yes" && \
  postconf -e "broken_sasl_auth_clients=yes" && \
  postconf -e "smtpd_relay_restrictions=permit_mynetworks permit_sasl_authenticated defer_unauth_destination" && \
  postconf -e "smtpd_sasl_security_options = noanonymous" && \
  postconf -e "maillog_file=/var/log/postfix.log" && \
  echo noreply | saslpasswd2 -c -p -u devprom.local noreply && \
  ln  /etc/sasldb2 /var/spool/postfix/etc/sasldb2 && \
  adduser postfix sasl && \
  touch /var/log/mail.log

COPY smtp/smtpd.conf /etc/postfix/sasl/smtpd.conf

#
RUN echo "* * * * * www-data /usr/bin/php /var/www/devprom/htdocs/core/processjobs.php >/dev/null 2>&1" >>  /etc/crontab
RUN echo "" >>  /etc/crontab
RUN mkdir -p /var/www/devprom

#
VOLUME /var/www/devprom

#
RUN mkdir /var/www/devprom/backup  && mkdir /var/www/devprom/update && \
  mkdir /var/www/devprom/files && mkdir /var/www/devprom/logs
RUN chown -R www-data:www-data /var/www/devprom && chmod -R 755 /var/www/devprom

#
COPY php/devprom.ini /etc/php/7.4/apache2/conf.d/
COPY php/policy.xml /etc/ImageMagick-6/
COPY apache2/devprom.conf /etc/apache2/sites-available/
COPY apache2/mpm_prefork.conf /etc/apache2/mods-enabled/
RUN rm /etc/apache2/sites-enabled/* && a2ensite devprom.conf

CMD ( set -e && \
  service cron start && \
  service postfix start && \
  chown www-data:www-data -R /var/www/devprom && \
  export APACHE_RUN_USER=www-data && export APACHE_RUN_GROUP=www-data && export APACHE_PID_FILE=/var/run/apache2/.pid && \
  export APACHE_RUN_DIR=/var/run/apache2 && export APACHE_LOCK_DIR=/var/lock/apache2 && export APACHE_LOG_DIR=/var/log/apache2 && \
  exec apache2 -DFOREGROUND )
_EOF_

docker build -t devprom/alm-app:latest .
docker push devprom/alm-app:latest
