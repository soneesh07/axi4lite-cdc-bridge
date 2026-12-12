#!/bin/sh
# usage: scripts/mutate.sh <id>   -> build/mut/<id>/rtl/ (broken copy of rtl/)
# usage: scripts/mutate.sh list
cd "$(dirname "$0")/.."
if [ "$1" = list ]; then grep -v '^#' scripts/mutations.tsv | cut -f1,3; exit 0; fi
line=$(grep -v '^#' scripts/mutations.tsv | awk -F'\t' -v id="$1" '$1==id')
[ -n "$line" ] || { echo "unknown mutation: $1"; exit 1; }
file=$(echo "$line" | cut -f2)
script=$(echo "$line" | cut -f4)
out=build/mut/$1/rtl
rm -rf build/mut/$1; mkdir -p $out
cp rtl/*.sv $out/
sed -i "$script" $out/$file
if cmp -s rtl/$file $out/$file; then echo "mutation did not change $file"; exit 1; fi
echo "$1: $(echo "$line" | cut -f3)"
echo "mutated copy in $out"
