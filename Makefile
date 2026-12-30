# getpath — 執行 make 查看常用指令。
# 可在命令列指定參數，例如 make install GP=yes BIN_DIR="$HOME/bin"。
SHELL := sh
GP ?= ask
BIN_DIR ?=
FILE ?= .
PORT ?= 4173
PYTHON ?= python3
REF ?= main
WEBSITE_ONLY ?= false
PUBLISHED ?= false
# 檔名或安裝目錄內的 $ 是字面字元。
override FILE := $(value FILE)
override BIN_DIR := $(value BIN_DIR)
export GP BIN_DIR FILE PORT PYTHON REF WEBSITE_ONLY PUBLISHED

MARKDOWN := README.md AGENTS.md CLAUDE.md
.DEFAULT_GOAL := help
.PHONY: help install build test lint fmt clean uninstall run dev test-site test-live

help: ## 顯示常用指令
	@printf 'getpath\n\n'
	@awk -F ':.*## ' '/^[a-z][a-z-]*:.*## / {printf "  make %-12s %s\n", $$1, $$2}' Makefile

install: ## 安裝 Shell 版，可指定 GP=ask、yes 或 no 及 BIN_DIR
uninstall: ## 移除 Shell 版，BIN_DIR 須與安裝時相同
# Git Bash 呼叫原生 make.exe 時可能會把路徑改成 Windows 格式。
install uninstall:
	@set -e; \
	case "$@:$$GP" in \
		uninstall:*) set -- --uninstall ;; \
		install:ask) set -- ;; \
		install:yes) set -- --with-gp ;; \
		install:no)  set -- --no-gp ;; \
		*) echo 'GP 必須是 ask、yes 或 no' >&2; exit 2 ;; \
	esac; \
	if [ -n "$$BIN_DIR" ]; then \
		if command -v cygpath >/dev/null; then BIN_DIR=$$(cygpath -u -- "$$BIN_DIR"); fi; \
		set -- "$$@" --bin-dir "$$BIN_DIR"; \
	fi; \
	sh install.sh "$$@"

build: ## 將目前 Git 提交的 CLI 和安裝程式打包成 dist/getpath-cli.zip
	mkdir -p dist
	git archive --format=zip --prefix=getpath-cli/ --output=dist/getpath-cli.zip HEAD -- \
		getpath getpath.ps1 install.sh install.ps1 README.md LICENSE

test: ## 在 GitHub Actions 執行完整測試，等待結果。預設 REF=main
	@set -eu; \
	url=$$(gh api --method POST 'repos/{owner}/{repo}/actions/workflows/test.yml/dispatches' \
		-H 'X-GitHub-Api-Version: 2026-03-10' -f "ref=$$REF" \
		-f "inputs[website_only]=$$WEBSITE_ONLY" -f "inputs[published]=$$PUBLISHED" \
		--jq '.html_url'); \
	printf '%s\n' "$$url"; \
	gh run watch "$${url##*/}" --interval 10 --exit-status

lint: ## 檢查 Shell、GitHub Actions 和 Markdown
	shellcheck getpath install.sh tests/*.sh
	actionlint
	markdown-fixer --check $(MARKDOWN)
	@set -e; for doc in $(MARKDOWN); do mhtml "$$doc" - --no-config --check >/dev/null; done

fmt: ## 自動修正 Markdown 格式
	markdown-fixer --write $(MARKDOWN)

clean: ## 只移除 make build 產生的 ZIP 檔
	rm -f dist/getpath-cli.zip

run: ## 直接執行 getpath，預設 FILE=.，會複製路徑
	@set -e; \
	if command -v cygpath >/dev/null; then FILE=$$(cygpath -u -- "$$FILE"); fi; \
	sh getpath -- "$$FILE"

dev: ## 預覽網站，預設 http://127.0.0.1:4173，可指定 PORT
	"$$PYTHON" -m http.server "$$PORT" --bind 127.0.0.1 --directory docs

test-site: ## 在 GitHub Actions 測試網站預覽及原始碼
	@$(MAKE) test WEBSITE_ONLY=true

test-live: ## 在 GitHub Actions 測試正式網站與公開安裝檔
	@$(MAKE) test PUBLISHED=true
