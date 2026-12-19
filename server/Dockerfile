FROM alpine:3.25.1
# Intranet page and SSH, so there is something to allow and something to block
RUN apk add --no-cache nginx openssh-server iproute2 && ssh-keygen -A \
    && mkdir -p /var/www/intranet
COPY index.html /var/www/intranet/index.html
COPY intranet.conf /etc/nginx/http.d/default.conf
COPY start.sh /start.sh
RUN chmod +x /start.sh
CMD ["/start.sh"]
