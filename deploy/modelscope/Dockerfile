FROM nginx:stable-trixie AS unpack
WORKDIR /opt/tantan
COPY app.tar.gz* /tmp/tantan-bundle/
RUN cat /tmp/tantan-bundle/app.tar.gz* | tar -xz \
    && gzip -k -6 web/index.wasm web/index.js

FROM nginx:stable-trixie
WORKDIR /opt/tantan
COPY --from=unpack /opt/tantan/ /opt/tantan/
RUN command -v setpriv && nginx -t -p /opt/tantan/ -c /opt/tantan/nginx.conf
EXPOSE 7860
ENTRYPOINT ["/opt/tantan/start.sh"]
