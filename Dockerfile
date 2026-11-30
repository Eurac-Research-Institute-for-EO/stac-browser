# Pinned major version (node:lts-alpine currently resolves to 26); bump deliberately.
FROM node:26-alpine AS build-step
ARG DYNAMIC_CONFIG=true
ARG historyMode="history"
ARG SB_CONFIG=""
ENV DYNAMIC_CONFIG="${DYNAMIC_CONFIG}"
ENV SB_historyMode="${historyMode}"
ENV SB_CONFIG="${SB_CONFIG}"

WORKDIR /app
COPY package*.json ./
# Reproducible install strictly from package-lock.json.
RUN npm ci
COPY . .
RUN \[ "${DYNAMIC_CONFIG}" == "true" \] && sed -i 's/<!--RC//;s/RC-->//' index.html
RUN npm run build


# Pinned to the nginx mainline minor (`1-alpine` floated across minors); bump deliberately.
FROM nginxinc/nginx-unprivileged:1.31-alpine
ARG pathPrefix="/"

USER root
# Pick up Alpine security fixes published after the base image was built.
# jq is needed by the entrypoint to build runtime-config.js.
RUN apk upgrade --no-cache && apk add --no-cache jq

COPY ./config.schema.json /etc/nginx/conf.d/config.schema.json
COPY --from=build-step /app/dist /usr/share/nginx/html
COPY --from=build-step /app/docker/default.conf /etc/nginx/conf.d/default.conf.template
COPY docker/docker-entrypoint.sh /docker-entrypoint.d/40-stac-browser-entrypoint.sh

# Remove default.conf so a skipped entrypoint fails loudly instead of serving nginx's welcome page.
# The web root must stay writable by nginx: the entrypoint rewrites index.html
# and writes runtime-config.js at startup. The entrypoint script itself stays
# root-owned and read-only for the runtime user.
RUN rm -f /etc/nginx/conf.d/default.conf && \
    chown -R nginx:nginx /usr/share/nginx/html && \
    chmod 755 /docker-entrypoint.d/40-stac-browser-entrypoint.sh

ENV SB_pathPrefix="${pathPrefix}"

EXPOSE 8080

STOPSIGNAL SIGTERM

USER 101:101
