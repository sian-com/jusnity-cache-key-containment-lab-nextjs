FROM node:22-alpine

WORKDIR /app
COPY package.json *.js ./

USER node
EXPOSE 8000
# 起動するアプリ（cache / store）は docker-compose.yml の command で選ぶ
