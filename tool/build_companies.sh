#!/usr/bin/env bash
# Builds the company register files the DevisOK app downloads, one per French
# department: build/companies/<department>.bin, gzipped lines of
# `siret <tab> NAME <tab> STREET <tab> postalCode <tab> TOWN <tab> legalCategory`
# in capitals without accents.
# Source: INSEE Sirene stock files on data.gouv.fr (Licence Ouverte 2.0). Only
# active establishments whose data may be passed on are kept.
# Run by .github/workflows/refresh-register.yml every month. Needs duckdb and
# python3. This is a copy of platform/packages/market_fr/tool/build_companies.sh
# that finds the newest Sirene files itself instead of pinning one release.
set -euo pipefail
cd "$(dirname "$0")/.."

# The newest stock files, found by their titles in the data.gouv.fr dataset.
api=https://www.data.gouv.fr/api/1/datasets/base-sirene-des-entreprises-et-de-leurs-etablissements-siren-siret/
find_url() {
  curl -fsSL "$api" | python3 -c '
import json, sys
name = sys.argv[1]
for r in json.load(sys.stdin)["resources"]:
    t = r.get("title", "")
    if ("Fichier " + name + " -") in t and "parquet" in t.lower():
        print(r["url"]); break
else:
    sys.exit("no file found for " + name)
' "$1"
}
units_url=$(find_url StockUniteLegale)
sites_url=$(find_url StockEtablissement)
echo "units: $units_url"
echo "sites: $sites_url"

src=build/sirene
out=build/companies
rm -rf "$src" "$out"
mkdir -p "$src" "$out"
curl -fL -o "$src/units.parquet" "$units_url"
curl -fL -o "$src/sites.parquet" "$sites_url"

db=$src/companies.db
if [ ! -f "$db" ]; then
  duckdb "$db.part" <<SQL
set preserve_insertion_order=false;
set memory_limit='8GB';
create macro clean(t) as upper(strip_accents(regexp_replace(coalesce(t, ''), '[\t\r\n]+', ' ', 'g')));
create table firms as
select s.siret,
  clean(coalesce(s.enseigne1Etablissement, s.denominationUsuelleEtablissement,
    u.denominationUsuelle1UniteLegale, u.denominationUniteLegale,
    nullif(trim(concat_ws(' ', u.prenomUsuelUniteLegale,
      coalesce(u.nomUsageUniteLegale, u.nomUniteLegale))), ''))) as name,
  clean(trim(concat_ws(' ', s.numeroVoieEtablissement,
    s.indiceRepetitionDernierNumeroVoieEtablissement,
    s.typeVoieEtablissement, s.libelleVoieEtablissement))) as line1,
  s.codePostalEtablissement as postal,
  clean(s.libelleCommuneEtablissement) as city,
  coalesce(u.categorieJuridiqueUniteLegale::varchar, '') as kind,
  case when s.codeCommuneEtablissement like '97%' or s.codeCommuneEtablissement like '98%'
    then left(s.codeCommuneEtablissement, 3) else left(s.codeCommuneEtablissement, 2) end as dep
from '$src/sites.parquet' s join '$src/units.parquet' u using (siren)
where s.etatAdministratifEtablissement = 'A'
  -- "P": the owner asked for their data not to be passed on.
  and s.statutDiffusionEtablissement = 'O' and u.statutDiffusionUniteLegale = 'O'
  and s.codePostalEtablissement is not null and s.codeCommuneEtablissement is not null;
delete from firms where name = '' or name like '%[ND]%' or postal = '[ND]';
SQL
  mv "$db.part" "$db"
fi

if [ "$#" -gt 0 ]; then
  departments=("$@")
else
  mapfile -t departments < <(duckdb -readonly -noheader -list "$db" 'select distinct dep from firms order by dep')
fi
for dep in "${departments[@]}"; do
  [[ "$dep" =~ ^[0-9AB]{2,3}$ ]] || continue
  duckdb -readonly "$db" "copy (
    select concat_ws(chr(9), siret, name, line1, postal, city, kind)
    from firms where dep = '$dep' order by name, siret
  ) to '$out/$dep.tsv' (header false, quote '', escape '', delimiter chr(1))"
  gzip -9 -n -c "$out/$dep.tsv" > "$out/$dep.bin"
  rm "$out/$dep.tsv"
  echo "$dep $(stat -c %s "$out/$dep.bin")"
done
du -sh "$out"
