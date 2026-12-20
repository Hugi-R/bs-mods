# syntax=docker/dockerfile:1

# Development container for building Beat Saber PC mods.
#
# The image contains the .NET SDK and the small set of tools used by the
# workflows in this repository. Game and mod DLLs are intentionally NOT baked
# in: mount a real install (or a collected Refs/ tree) and pass BeatSaberDir.
#
# Build (match your host UID/GID so mounted sources stay writable):
#
#   docker build \
#     --build-arg USER_UID="$(id -u)" \
#     --build-arg USER_GID="$(id -g)" \
#     -t bs-mods .
#
# Podman works the same way; add --userns=keep-id when running the container
# on a rootless setup (see docs/01-dev-environment.md).

FROM ubuntu:26.04

ARG DEBIAN_FRONTEND=noninteractive
ARG USER_NAME=dev
ARG USER_UID=1000
ARG USER_GID=1000

ENV DOTNET_CLI_TELEMETRY_OPTOUT=1 \
    DOTNET_NOLOGO=1 \
    DOTNET_SKIP_FIRST_TIME_EXPERIENCE=1 \
    DOTNET_ROOT=/usr/lib/dotnet \
    NUGET_PACKAGES=/home/${USER_NAME}/.nuget/packages \
    PATH=/usr/lib/dotnet:${PATH}

# dotnet-sdk-10.0 is Ubuntu's LTS SDK. It can still target net48; the game's
# Managed/ folder supplies the framework assemblies (see docs/02-building.md).
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        ca-certificates \
        curl \
        dotnet-sdk-10.0 \
        file \
        git \
        jq \
        libicu-dev \
        mono-devel \
        openssh-client \
        sshpass \
        unzip \
        zip \
    && rm -rf /var/lib/apt/lists/*

# The base image ships an "ubuntu" user at UID/GID 1000. Remove it first so the
# requested host UID/GID can be used without a conflict.
RUN set -eux; \
    userdel --remove ubuntu 2>/dev/null || true; \
    groupdel ubuntu 2>/dev/null || true; \
    if getent group "${USER_GID}" >/dev/null; then \
        groupmod --new-name "${USER_NAME}" \
            "$(getent group "${USER_GID}" | cut -d: -f1)"; \
    else \
        groupadd --gid "${USER_GID}" "${USER_NAME}"; \
    fi; \
    if getent passwd "${USER_UID}" >/dev/null; then \
        existing_user="$(getent passwd "${USER_UID}" | cut -d: -f1)"; \
        usermod --login "${USER_NAME}" --home "/home/${USER_NAME}" \
            --move-home --gid "${USER_GID}" "${existing_user}"; \
    else \
        useradd --uid "${USER_UID}" --gid "${USER_GID}" \
            --create-home --shell /bin/bash "${USER_NAME}"; \
    fi; \
    mkdir -p /workspace "${NUGET_PACKAGES}"; \
    chown -R "${USER_UID}:${USER_GID}" "/home/${USER_NAME}" /workspace

USER ${USER_NAME}

WORKDIR /workspace

# Fail the build early if the SDK is not usable.
RUN dotnet --info
