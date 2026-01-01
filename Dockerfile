FROM alpine:3.20
RUN apk add --no-cache bash curl jq coreutils npm
RUN npm install -g @bitwarden/cli@2024.6.0
COPY lib/ /plugin/lib/
COPY plugin.sh /plugin/
ENTRYPOINT ["bash", "/plugin/plugin.sh"]
