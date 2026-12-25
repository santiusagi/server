FROM debian:bookworm-slim
# Set this to the same Godot version you use in the editor.
ARG GODOT_VERSION=4.3
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl unzip libfontconfig1 \
 && curl -fsSL -o /tmp/godot.zip https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}-stable/Godot_v${GODOT_VERSION}-stable_linux.x86_64.zip \
 && unzip /tmp/godot.zip -d /tmp && mv /tmp/Godot_v${GODOT_VERSION}-stable_linux.x86_64 /usr/local/bin/godot \
 && rm /tmp/godot.zip
WORKDIR /app
COPY . .
CMD ["godot", "--headless", "--path", "/app", "--", "--server"]
