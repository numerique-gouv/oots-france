# The image the end-to-end suite runs the kit's two example servers in — a
# Node image of its own: neither Node nor npm enters the application's image.
FROM node:24-slim

WORKDIR /kit
COPY package.json package-lock.json ./
RUN npm ci --no-audit --no-fund

COPY src src
COPY bin bin
# Owned by `node`: `oots-france cle` writes each example's key into its `.env`.
COPY --chown=node:node exemples exemples
RUN ln -s /kit/bin/oots-france.js /usr/local/bin/oots-france

USER node
