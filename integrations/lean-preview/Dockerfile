FROM node:22-alpine
WORKDIR /app
COPY server.mjs manifest.json catalog.json ./
USER node
EXPOSE 8080
CMD ["node", "server.mjs"]
