FROM python:3.11-slim

RUN apt-get update && apt-get install -y \
    git curl wget jq \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /opt/osint-tools

# Installer les outils OSINT
RUN pip install --no-cache-dir blackbird maigret holehe sherlock-project socialscan ignorant

# PhoneInfoga
RUN curl -sSL https://raw.githubusercontent.com/sundowndev/phoneinfoga/master/support/scripts/install | bash \
    && mv ./phoneinfoga /usr/local/bin/ 2>/dev/null || true

RUN mkdir -p /results

CMD ["bash"]
