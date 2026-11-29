#TODO: Update the value in /config/packages/doctrine.yaml as well
ARG MARIADB_VERSION=13.1.2

FROM mariadb:${MARIADB_VERSION}
#Copying files for initial restore. Only really needed in case no physical backup (from mariadb-backup or alternatives) is available
#COPY --chown=root ./build/DDL/*.sql /docker-entrypoint-initdb.d/
#may actually need this, since Mroonga requires a thing https://mariadb.com/kb/en/about-mroonga/

# Default values
ARG PUID=1000
ARG PGID=1000

# Modify UID and GID for the mysql user to match host
RUN groupmod -o -g "${PGID}" mysql && usermod -o -u "${PUID}" -g "${PGID}" mysql

ENV MARIADB_AUTO_UPGRADE=true \
    MARIADB_ROOT_HOST=localhost \
    MARIADB_RANDOM_ROOT_PASSWORD=true \
    MARIADB_MYSQL_LOCALHOST_USER=true \
    LD_PRELOAD="/usr/lib/x86_64-linux-gnu/libjemalloc.so.2"

# Need LZ4 compression plugin for MariaDB, and 7zip for backups compression
RUN apt-get -y update && \
    apt-get -y --no-install-recommends upgrade && \
    apt-get -y --no-install-recommends install mariadb-plugin-provider-lz4=${MARIADB_VERSION}* 7zip && \
    apt-get -y autoremove && \
    apt-get clean

HEALTHCHECK --start-period=120s --interval=10s --timeout=5s --retries=3 CMD ["healthcheck.sh", "--defaults-file=/etc/mysql/conf.d/my.cnf", "--connect", "--innodb_initialized", "--innodb_buffer_pool_loaded", "--mariadbupgrade"]

RUN mkdir -p /run/mysqld && chown -R ${PUID}:${PGID} /run/mysqld

# Copy entrypoint script
COPY entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod 755 /usr/local/bin/entrypoint.sh

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
