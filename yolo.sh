#!/bin/bash

while true; do
    opencode run "继续答题" --auto true --agent "CTF-Master"
    for i in $(seq 1 5); do
        opencode run "继续答题" --auto true --agent "CTF-Master" -c'
    done
done
