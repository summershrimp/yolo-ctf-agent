FROM ubuntu:24.04 AS stage1

SHELL ["/bin/bash", "-o", "pipefail", "-c"]

ENV DEBIAN_FRONTEND=noninteractive
ENV LANG=C.UTF-8
ENV LC_ALL=C.UTF-8
ENV PATH=/opt/ctf-venv/bin:$PATH
ENV CI=1
ENV CHROME_DEVTOOLS_MCP_NO_USAGE_STATISTICS=1
ENV CHROME_DEVTOOLS_MCP_NO_UPDATE_CHECKS=1

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        bash \
        binutils \
        build-essential \
        ca-certificates \
        curl \
        file \
        gdb-multiarch \
        git \
        gnupg \
        jq \
        less \
        ltrace \
        netcat-openbsd \
        patchelf \
        python3 \
        python3-dev \
        python3-pip \
        python3-venv \
        socat \
        strace \
        tmux \
        unzip \
        vim-tiny \
        wget \
        xz-utils \
    && rm -rf /var/lib/apt/lists/*

RUN install -d -m 0755 /etc/apt/keyrings \
    && curl -fsSL https://dl.google.com/linux/linux_signing_key.pub \
        | gpg --dearmor -o /etc/apt/keyrings/google-linux.gpg \
    && printf '%s\n' \
        'deb [arch=amd64 signed-by=/etc/apt/keyrings/google-linux.gpg] http://dl.google.com/linux/chrome/deb/ stable main' \
        > /etc/apt/sources.list.d/google-chrome.list \
    && curl -fsSL https://deb.nodesource.com/setup_24.x | bash - \
    && apt-get update \
    && apt-get install -y --no-install-recommends \
        google-chrome-stable \
        nodejs \
    && rm -rf /var/lib/apt/lists/*

RUN npm install -g opencode-ai chrome-devtools-mcp

RUN python3 -m venv /opt/ctf-venv \
    && /opt/ctf-venv/bin/python -m pip install --upgrade pip setuptools wheel \
    && /opt/ctf-venv/bin/python -m pip install pwntools \
    && rm -rf /root/.cache/pip /var/lib/apt/lists/*

RUN printf '%s\n' \
        '#!/usr/bin/env bash' \
        'set -euo pipefail' \
        'exec google-chrome-stable --headless=new --no-sandbox --disable-dev-shm-usage "$@"' \
        > /usr/local/bin/headless-chromium \
    && chmod +x /usr/local/bin/headless-chromium \
    && printf '%s\n' \
        '#!/usr/bin/env bash' \
        'set -euo pipefail' \
        'user_data_dir="${CHROME_USER_DATA_DIR:-/tmp/chrome-devtools-mcp-profile}"' \
        'port="${CHROME_REMOTE_DEBUGGING_PORT:-9222}"' \
        'mkdir -p "$user_data_dir"' \
        'google-chrome-stable --headless=new --no-sandbox --disable-dev-shm-usage --remote-debugging-address=127.0.0.1 --remote-debugging-port="$port" --user-data-dir="$user_data_dir" about:blank >/tmp/headless-chromium.log 2>&1 &' \
        'chrome_pid="$!"' \
        'trap '"'"'kill "$chrome_pid" >/dev/null 2>&1 || true'"'"' EXIT' \
        'for _ in $(seq 1 100); do' \
        '  if curl -fsS "http://127.0.0.1:${port}/json/version" >/dev/null 2>&1; then' \
        '    break' \
        '  fi' \
        '  sleep 0.1' \
        'done' \
        'exec chrome-devtools-mcp --browser-url="http://127.0.0.1:${port}" "$@"' \
        > /usr/local/bin/chrome-devtools-mcp-headless \
    && chmod +x /usr/local/bin/chrome-devtools-mcp-headless

WORKDIR /work

FROM stage1 AS stage-ida
ADD softwares/ida-pro_91_x64linux.run /work/ida-pro_91_x64linux.run

RUN chmod +x /work/ida-pro_91_x64linux.run && \
    mkdir -p /root/.local/share/applications/ && \
    /work/ida-pro_91_x64linux.run --prefix /opt/ida-pro --mode unattended

ADD softwares/keygen3.py /opt/ida-pro/keygen3.py

RUN cd /opt/ida-pro && python3 /opt/ida-pro/keygen3.py && \
    rm /opt/ida-pro/keygen3.py && \
    mv libida.so.patched libida.so && \
    mv libida32.so.patched libida32.so 
    

FROM stage1

COPY --from=stage-ida /opt/ida-pro /opt/ida-pro

ADD opencode /root/.config/opencode
ADD softwares/ida.reg /root/.idapro/ida.reg

RUN mv /opt/ida-pro/idapro.hexlic /root/.idapro/ && \
    /opt/ida-pro/idapyswitch --auto-apply && \
    python /opt/ida-pro/idalib/python/py-activate-idalib.py && \
    pip install https://github.com/mrexodia/ida-pro-mcp/archive/refs/heads/main.zip
    
ADD yolo.sh /yolo.sh
ADD entrypoint.sh /entrypoint.sh

RUN chmod +x /yolo.sh /entrypoint.sh

ENV OPENCODE_DISABLE_MODELS_FETCH=true
ENV LLM_API="https://api.deepseek.com" LLM_MODEL=deepseek-v4-pro

CMD ["/yolo.sh"]



