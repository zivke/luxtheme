# Lux Theme build helpers.
#
# In the devcontainer the Android SDK (ANDROID_HOME) and adb are already set
# up. The release key is deliberately not there: see README.md, Signing. Outside it,
# set ANDROID_HOME or TOOLS yourself as README.md describes.
# Override any variable on the command line, e.g. `make run DEVICE=192.168.1.50:5555`.

PACKAGE   ?= app.luxtheme
ACTIVITY  ?= .MainActivity
# Signed on the host (README.md, Signing); the container only builds UNSIGNED and DEBUG_APK.
APK       ?= luxtheme.apk
UNSIGNED  := luxtheme-unsigned.apk
DEBUG_APK := luxtheme-debug.apk
ADB_PORT  ?= 5555
# Address for `make connect`. Set LUXTHEME_DEVICE_IP on the host to preset it.
DEVICE_IP ?=
# adb serial, only needed when more than one device is attached.
DEVICE    ?=

ADB       := adb $(if $(DEVICE),-s $(DEVICE))
TEST_OUT  := build/test

# Files to format and lint, with new ones that aren't committed yet and without deleted ones (wildcard drops those).
FILES      = $(wildcard $(shell git ls-files --cached --others --exclude-standard '$(1)'))
JAVA       = $(call FILES,*.java)
SHELL_SRC  = $(call FILES,*.sh)

.DEFAULT_GOAL := build
.PHONY: build debug test format lint check connect install run install-debug run-debug stop uninstall logcat clean help

## build: the release APK, unsigned (luxtheme-unsigned.apk)
build:
	./build.sh

## debug: the debug APK (luxtheme-debug.apk), a separate app next to the release
debug:
	./build.sh --debug

## test: run the debounce-logic test on the local JVM (no device needed)
test:
	@mkdir -p $(TEST_OUT)
	javac -Xlint:all -Werror -d $(TEST_OUT) src/app/luxtheme/Debouncer.java test/app/luxtheme/DebouncerTest.java
	java -ea -cp $(TEST_OUT) app.luxtheme.DebouncerTest

## format: format all Java, shell and Python code
format:
	@git rev-parse --is-inside-work-tree >/dev/null
	clang-format -i $(JAVA)
	shfmt -w $(SHELL_SRC)
	ruff check --fix --select I tools
	ruff format tools

## lint: check the formatting and look for mistakes, without changing anything
lint:
	@git rev-parse --is-inside-work-tree >/dev/null
	clang-format --dry-run -Werror $(JAVA)
	shfmt -d $(SHELL_SRC)
	shellcheck $(SHELL_SRC)
	ruff format --check tools
	ruff check tools

## check: everything CI runs: lint, test, debug and release build, with compiler warnings as errors
check: lint test
	STRICT=1 ./build.sh --debug
	STRICT=1 ./build.sh

## connect: attach to the device over the network (make connect DEVICE_IP=192.168.1.50)
connect:
	@if [ -z "$(DEVICE_IP)" ]; then \
		echo ">> usage: make connect DEVICE_IP=<address of the device>"; exit 1; \
	fi
	adb connect $(DEVICE_IP):$(ADB_PORT)
	adb devices

## install: install the signed luxtheme.apk, keeping the app's settings; doesn't build or sign
install:
	@[ -f $(APK) ] || { echo ">> no $(APK): sign $(UNSIGNED) on the host first (README.md, Signing)"; exit 1; }
	$(ADB) install -r $(APK)

## run: install, then open the app
run: install
	$(ADB) shell am start -n $(PACKAGE)/$(ACTIVITY)

## install-debug: build the debug APK and install it
install-debug: debug
	$(ADB) install -r $(DEBUG_APK)

## run-debug: install-debug, then open it
run-debug: install-debug
	$(ADB) shell am start -n $(PACKAGE).debug/$(PACKAGE)$(ACTIVITY)

## stop: force-stop the app and its monitor service
stop:
	$(ADB) shell am force-stop $(PACKAGE)

## uninstall: remove the app from the device
uninstall:
	$(ADB) uninstall $(PACKAGE)

## logcat: follow the app's log output (the app must be running)
logcat:
	@pid=$$($(ADB) shell pidof -s $(PACKAGE) | tr -d '\r'); \
	if [ -z "$$pid" ]; then echo ">> $(PACKAGE) is not running"; exit 1; fi; \
	$(ADB) logcat --pid=$$pid

## clean: remove build output
clean:
	rm -rf build $(APK) $(UNSIGNED) $(DEBUG_APK)

## help: list targets
help:
	@grep -hE '^## ' $(MAKEFILE_LIST) | sed 's/^## /  /'
