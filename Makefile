test:
	@bash tests/run.sh

lint:
	@if command -v shellcheck >/dev/null 2>&1; then \
	  shellcheck -S warning -x bin/*imgtoolbox lib/*.sh commands/*.sh tests/*.sh; \
	else echo "shellcheck not installed, skipping"; fi
