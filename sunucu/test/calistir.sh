#!/usr/bin/env bash
# Şemayı boş bir PostgreSQL veritabanına kurar ve erişim testlerini çalıştırır.
# Kullanım: PGHOST=... PGUSER=... sunucu/test/calistir.sh
set -euo pipefail
cd "$(dirname "$0")"
db="${1:-ofis_test}"
psql -qX -d postgres -c "drop database if exists $db" -c "create database $db"
psql -qX -v ON_ERROR_STOP=1 -d "$db" -f taklit.sql -f ../sema.sql
psql -qX -v ON_ERROR_STOP=1 -d "$db" -f ../sema.sql # ikinci kurulum da hatasız olmalı
psql -qXt -v ON_ERROR_STOP=1 -d "$db" -f erisim_testi.sql 2>&1 | grep -v '^\s*$' | grep -E 'tamam:|BAŞARISIZ|ERROR|HATA' | sed 's/.*NOTICE: *//'
