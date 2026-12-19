ARG VERSION=v2.8.2-linux
FROM thijsvanloef/palworld-server-docker:${VERSION} AS vanilla

# These stages are skipped by BuildKit for vanilla. Keep all third-party
# code outside the Steam install so switching back removes the hooks.
FROM vanilla AS loader
ARG RELEASE_HOST=github.com
ARG SOURCE_HOST=codeload.github.com
ADD --checksum=sha256:9c472b62a633877acddf2dcaf61826583f0d50b2c4e11723c71da5a4ea81abd9 https://${RELEASE_HOST}/BlackBookOfficial/ue4ss-linux-palworld/releases/download/v1.0.2-palworld-linux/ue4ss-linux-palworld-v1.0.2-palworld-linux.tar.gz /tmp/loader.tar.gz
RUN mkdir ue4ss \
    && tar -xzf /tmp/loader.tar.gz -C ue4ss ./libUE4SS.so ./UE4SS-settings.ini ./MemberVariableLayout.ini ./Mods/shared \
    && touch ue4ss/Mods/mods.txt \
    && ldd ue4ss/libUE4SS.so > /tmp/dependencies 2>&1 \
    && ! grep -E 'not found' /tmp/dependencies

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
