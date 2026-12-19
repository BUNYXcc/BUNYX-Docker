ARG VERSION=v2.8.2-linux
FROM thijsvanloef/palworld-server-docker:${VERSION} AS vanilla

# These stages are skipped by BuildKit for vanilla. Keep all third-party
# code outside the Steam install so switching back removes the hooks.
FROM vanilla AS loader
ARG RELEASE_HOST=github.com
ARG SOURCE_HOST=codeload.github.com
# Use the standalone GH1 binary and only the Qiiks settings/layout/helpers.
# Do not extract old address overrides, signature scripts or bundled mods.
ADD --checksum=sha256:a360b169bd501bf73d3a22502e4e44e9515ab233241aa83c84d0b701a2bb6c8e https://${RELEASE_HOST}/Qiiks/ue4ss-linux-palworld/releases/download/v1.0.4-palworld-linux/ue4ss-linux-palworld-v1.0.4-palworld-linux.tar.gz /tmp/settings.tar.gz
ADD --checksum=sha256:db452e8bfa84572005a3dc7187f46a35c9a1ee7d15ab87f08cdc9790f0319f59 https://${RELEASE_HOST}/CptCappi/ue4ss-linux-palworld/releases/download/v1.0.4-gh1-exp.1/libUE4SS.so ./ue4ss/libUE4SS.so
RUN chmod 0644 ue4ss/libUE4SS.so \
    && tar -xzf /tmp/settings.tar.gz -C ue4ss ./UE4SS-settings.ini ./MemberVariableLayout.ini ./Mods/shared \
    && touch ue4ss/Mods/mods.txt \
    && sed -i -e '/^\[General\]/a DebugLogLevel = 1' \
        -e 's/^EnableHotReloadSystem = .*/EnableHotReloadSystem = 0/' \
        -e 's/^SigScannerNumThreads = .*/SigScannerNumThreads = 3/' ue4ss/UE4SS-settings.ini \
    && grep -qx 'GuiConsoleEnabled = 0' ue4ss/UE4SS-settings.ini \
    && ldd -r ue4ss/libUE4SS.so > /tmp/dependencies 2>&1 \
    && ! grep -E 'not found|undefined symbol' /tmp/dependencies

# Scope preload to the final game invocation as steam. Fail the build
# if upstream changes the launch line, leaving init and SteamCMD untouched.
RUN test "$(grep -Fxc '"${STARTCOMMAND[@]}"' start.sh)" = 1 \
    && sed -i '/^"\${STARTCOMMAND\[@\]}"$/s|^|LD_PRELOAD='"$PWD"'/ue4ss/libUE4SS.so |' start.sh \
    && grep -Fqx 'LD_PRELOAD='"$PWD"'/ue4ss/libUE4SS.so "${STARTCOMMAND[@]}"' start.sh

FROM loader AS admin
ADD --checksum=sha256:eea430ddbf25c5a50b04597a407962729857863e1d49d260ece7c0ded24f1a8d https://${SOURCE_HOST}/dkoz/AdminCommands/tar.gz/22ffb3916caa696f5246079bffdd4316b4ec5661 /tmp/admin.tar.gz
RUN tar -xzf /tmp/admin.tar.gz -C ue4ss/Mods --strip-components=1 AdminCommands-22ffb3916caa696f5246079bffdd4316b4ec5661/AdminCommands/Scripts \
    && cd ue4ss/Mods/AdminCommands/Scripts/config \
    && sed -i '/12345678000000000000000000000000/d; s/chat = true/chat = false/; s/command = true/command = false/' config.lua \
    && ln -sf /palworld/admin-bans.json bans.json \
    && echo 'AdminCommands : 1' > ../../../mods.txt

FROM vanilla AS default
