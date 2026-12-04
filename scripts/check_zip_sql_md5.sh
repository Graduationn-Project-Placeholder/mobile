#!/usr/bin/env bash
# Compare the SQL shipped inside the app zip with the copies held in the Drive
# folder, before the zip is uploaded. The v11 zip shipped a stale 003 while the
# Drive copy was current; this check is what catches that.
#
#   scripts/check_zip_sql_md5.sh <app.zip> <dir with the Drive SQL files>
#
# <dir> holds 001_schema.sql, 002_policies.sql and 003_app_alignment.sql
# downloaded from the EcoWatt Drive folder 02 SQL. Exits non-zero on any
# mismatch or missing file.
set -u
zip_path=${1:?usage: check_zip_sql_md5.sh <app.zip> <dir with the Drive SQL files>}
sql_dir=${2:?usage: check_zip_sql_md5.sh <app.zip> <dir with the Drive SQL files>}
tmp=$(mktemp -d) || exit 1
unzip -q "$zip_path" -d "$tmp" || { rm -rf "$tmp"; exit 1; }
status=0
for name in 001_schema.sql 002_policies.sql 003_app_alignment.sql; do
  inside=$(find "$tmp" -path "*/supabase/migrations/$name" -print -quit)
  if [ -z "$inside" ]; then
    echo "MISSING in zip: $name"
    status=1
    continue
  fi
  a=$(md5sum "$inside" | cut -d' ' -f1)
  b=$(md5sum "$sql_dir/$name" | cut -d' ' -f1)
  if [ "$a" = "$b" ]; then
    echo "ok   $name $a"
  else
    echo "DIFF $name zip=$a drive=$b"
    status=1
  fi
done
rm -rf "$tmp"
exit $status
