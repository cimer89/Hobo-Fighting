#!/bin/sh
# Generuje wszystkie grafiki planszy i atlas: sh build_all.sh  (wymaga: pip install cairocffi pillow)
cd "$(dirname "$0")" && python3 gen_ground.py && python3 gen_facades.py >/dev/null && python3 gen_props.py && python3 pack.py
