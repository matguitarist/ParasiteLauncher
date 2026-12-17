#!/bin/zsh
# Runs the in-app self-test against a fresh store in /tmp. Exit code 0 when every check passed.
# Set PE_DISCS to your own disc images (paths separated by ":") to check them too; they are read in place.
set -u
rm -rf ~/Library/Saved\ Application\ State/com.mathieuares.parasitelauncher.savedState
store=/tmp/ParasiteLauncher-self.store
rm -f $store $store-shm $store-wal ${store:r}.log
rm -rf ${store:r}-data
APP_STORE=$store ~/Applications/ParasiteLauncher.app/Contents/MacOS/ParasiteLauncher --selftest
