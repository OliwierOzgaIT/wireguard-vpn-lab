FROM alpine:3.25.1
# wg-quick is a bash script, so bash is needed too
RUN apk add --no-cache wireguard-tools bash iptables iproute2 curl tcpdump netcat-openbsd
COPY start.sh /start.sh
RUN chmod +x /start.sh
CMD ["/start.sh"]
