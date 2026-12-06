FROM debian:bookworm-slim
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates libfontconfig1 libglib2.0-0 libfreetype6 libx11-6 libxcursor1 libxrandr2 libxinerama1 libxi6 libxxf86vm1 libxrender1 libxfixes3 libasound2 libudev1 libdbus-1-3 \
 && rm -rf /var/lib/apt/lists/*
WORKDIR /app
COPY build/server/Kadi.x86_64 build/server/Kadi.pck /app/
RUN chmod +x /app/Kadi.x86_64
EXPOSE 8080
ENTRYPOINT ["/app/Kadi.x86_64", "--headless"]
