.PHONY: build package run install uninstall clean

build:
	./scripts/build.sh

package:
	./scripts/package.sh

run: build
	open -n "./build/Memory Capsule.app"

install:
	./scripts/install.sh

uninstall:
	./scripts/uninstall.sh

clean:
	rm -rf ./build ./dist
