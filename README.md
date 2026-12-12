# DevisOK data

Files the DevisOK app downloads to work without a network.

## Company register

The release [`current`](../../releases/tag/current) holds one file per French department, `<department>.bin`: gzipped, tab-separated lines of SIRET, name, street, postal code, town and legal category.

- **Source:** INSEE, Sirene stock files of 2026-12-01, published on [data.gouv.fr](https://www.data.gouv.fr/datasets/base-sirene-des-entreprises-et-de-leurs-etablissements-siren-siret).
- **Licence:** [Licence Ouverte / Open Licence 2.0](https://www.etalab.gouv.fr/licence-ouverte-open-licence/).
- **Changes made:** only active establishments are kept; those whose owner asked for their data not to be passed on are left out; names are written in capitals without accents.
- **Purpose:** filling in a business client on a quote. Not for canvassing.

## How it is refreshed

INSEE publishes a new Sirene stock on the 1st of each month. The workflow
[`refresh-register.yml`](.github/workflows/refresh-register.yml) runs on the 3rd, finds
the newest files on data.gouv.fr, rebuilds the departments with
[`tool/build_companies.sh`](tool/build_companies.sh) and replaces the files of the
`current` release. It can also be started by hand.

## Your data

To stop your details being passed on, ask INSEE to change your [diffusion status](https://www.insee.fr/fr/information/7456564). It applies here at the next update of these files.
