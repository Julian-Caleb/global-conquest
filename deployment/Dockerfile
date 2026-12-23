FROM debian:bookworm-slim

RUN apt-get update \
    && apt-get install -y --no-install-recommends swi-prolog-nox \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app
COPY . .

ENV PORT=10000
EXPOSE 10000

CMD ["swipl", "-q", "-s", "deployment/render_start.pl"]
