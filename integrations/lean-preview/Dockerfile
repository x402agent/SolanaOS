FROM node:22-alpine
WORKDIR /app
COPY server.mjs manifest.json catalog.json lean-admission.mjs lean-admission.test.mjs ./
RUN node --test lean-admission.test.mjs
USER node
EXPOSE 8080
CMD ["node", "server.mjs"]
