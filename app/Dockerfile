FROM nginx:stable-alpine
ARG VERSION=v1
ARG COLOR="rgb(106, 90, 205)"
COPY index.html /usr/share/nginx/html/index.html
RUN sed -i -e "s/__VERSION__/${VERSION}/g" -e "s/__COLOR__/${COLOR}/g" /usr/share/nginx/html/index.html
