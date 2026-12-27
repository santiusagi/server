FROM debian:bookworm-slim
# Set this to the same Godot version you use in the editor.
ARG GODOT_VERSION=4.8
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl unzip libfontconfig1 \
 && curl -fsSL -o /tmp/godot.zip https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}-stable/Godot_v${GODOT_VERSION}-stable_linux.x86_64.zip \
 && unzip /tmp/godot.zip -d /tmp && mv /tmp/Godot_v${GODOT_VERSION}-stable_linux.x86_64 /usr/local/bin/godot \
 && rm /tmp/godot.zip
WORKDIR /app
COPY . .
# Stop the build with a clear message if a needed file is not in the repo.
RUN for f in project.godot menu.tscn main.tscn scripts/net.gd scripts/menu.gd scripts/main.gd \
      scripts/fighter.gd scripts/characters.gd scripts/select.gd scripts/intro.gd \
      scripts/ui_sounds.gd scripts/core.gdshader; do \
      [ -f "$f" ] || { echo "MISSING FILE: $f"; missing=1; }; \
    done; \
    [ -z "$missing" ] || { echo "Files in the repo:"; find . -type f -not -path "./.git/*"; exit 1; }
# Import the project once, so scripts and resources can be loaded.
RUN godot --headless --path /app --import
CMD ["godot", "--headless", "--path", "/app", "--", "--server"]
