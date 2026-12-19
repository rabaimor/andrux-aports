#!/bin/sh
# here opensysusers would run on each changed folder
echo "trigger: uid=$(id -u) cwd=$(pwd) folders=$* files=$(for d; do ls ${d#/}; done)" >> /data/local/tmp/apkt/markers
