FROM python:3.13-alpine@sha256:2dafa4c95926379dcc636436837cce19e084c7c42cf65f141e011529febca06e
WORKDIR /app
COPY api/server.py ./
COPY web/ /web/
RUN chmod -R a+rX /app /web
USER 65532:65532
ENTRYPOINT ["python3", "-IBu", "/app/server.py"]
