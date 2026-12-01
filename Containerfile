FROM debian:13-slim AS s6-overlay

RUN apt-get update && \
	DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
		ca-certificates curl xz-utils

ADD https://github.com/just-containers/s6-overlay/releases/latest/download/s6-overlay-noarch.tar.xz.sha256 /tmp/s6-latest.sha256

RUN set -eu; \
	case "$(dpkg --print-architecture)" in \
		amd64) arch=x86_64 ;; \
		arm64) arch=aarch64 ;; \
		*) echo 'Unsupported s6-overlay architecture' >&2; exit 1 ;; \
	esac; \
	latest_url="$(curl -fsSLI -o /dev/null -w '%{url_effective}' \
		https://github.com/just-containers/s6-overlay/releases/latest)"; \
	version="${latest_url##*/v}"; \
	case "$version" in \
		''|.*|*.|*[!0-9.]*) echo "Unexpected s6-overlay release URL: $latest_url" >&2; exit 1 ;; \
	esac; \
	url="https://github.com/just-containers/s6-overlay/releases/download/v${version}"; \
	mkdir -p /s6-root/usr/local/share/debian-slim-zsh; \
	cd /tmp; \
	curl -fsSL "$url/s6-overlay-noarch.tar.xz" -o s6-overlay-noarch.tar.xz; \
	curl -fsSL "$url/s6-overlay-noarch.tar.xz.sha256" -o s6-overlay-noarch.tar.xz.sha256; \
	curl -fsSL "$url/s6-overlay-$arch.tar.xz" -o "s6-overlay-$arch.tar.xz"; \
	curl -fsSL "$url/s6-overlay-$arch.tar.xz.sha256" -o "s6-overlay-$arch.tar.xz.sha256"; \
	sha256sum -c s6-overlay-noarch.tar.xz.sha256; \
	sha256sum -c "s6-overlay-$arch.tar.xz.sha256"; \
	tar -C /s6-root -Jxpf s6-overlay-noarch.tar.xz; \
	tar -C /s6-root -Jxpf "s6-overlay-$arch.tar.xz"; \
	printf '%s\n' "$version" > /s6-root/usr/local/share/debian-slim-zsh/s6-overlay-version

FROM debian:13-slim

ENV LANG=en_US.UTF-8 \
	DO_NOT_TRACK=1 \
	S6_KEEP_ENV=1 \
	S6_BEHAVIOUR_IF_STAGE2_FAILS=2

USER root

COPY rootfs/ /

RUN chmod 755 /usr/sbin/policy-rc.d /usr/local/bin/as-admin && \
	apt-get update && \
	DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
		ca-certificates curl locales procps sudo tmux tzdata util-linux zsh && \
	echo 'en_US.UTF-8 UTF-8' > /etc/locale.gen && \
	locale-gen && \
	rm -rf /var/lib/apt/lists/*

COPY --from=s6-overlay /s6-root/ /

COPY src/init.sh src/.zshenv src/.zshrc /etc/skel/
COPY src/_init.sh /usr/local/share/zsh/site-functions/_init.sh
COPY init.sh /usr/local/share/debian-slim-zsh/init.sh
COPY init.d/ /usr/local/share/debian-slim-zsh/init.d/

RUN chmod 755 /etc/skel/init.sh && \
	groupadd --gid 1000 admin && \
	useradd --uid 1000 --gid 1000 --create-home --shell /usr/bin/zsh admin && \
	chmod 440 /etc/sudoers.d/admin && \
	visudo -cf /etc/sudoers && \
	dpkg-query -W > /usr/local/share/debian-slim-zsh/packages.tsv

WORKDIR /home/admin
ENTRYPOINT ["/init"]
CMD ["/usr/local/bin/as-admin", "/usr/bin/zsh", "-l"]
