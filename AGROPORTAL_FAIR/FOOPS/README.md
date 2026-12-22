# FOOPS! assessments of AgroPortal ontologies

Representation as OQUO-compliant RDF of the FAIRness assessments that [FOOPS!](https://w3id.org/foops/) 0.4.0 produces for ontologies of [AgroPortal](https://agroportal.eu/), according to the [FAIR quality model](../../OQUO_EVALUATION/README.md#the-fair-quality-model).

FOOPS! assesses the same versions of the same ontologies whose assessments by AgroPortal, with its own deployment of O'FAIRe, are represented in [`../OFAIRE`](../OFAIRE/). Since both are identified by the same version IRIs, the results of both tools can be queried and combined ontology by ontology.

The results are described with the same [`oquo-foops`](../../modules/oquo-foops.owl) module (`https://purl.org/oquo-foops`) as the [evaluation of the OQUO core with FOOPS!](../../OQUO_EVALUATION/FOOPS/), and attributed to the software agent of FOOPS! 0.4.0.

## How the assessments are obtained

The assessed ontologies are those selected in `../agroportal_iris_<date>.csv` (`selected=true`), each one identified by its version IRI; see [how the ontologies are selected](../README.md#how-the-ontologies-are-selected-and-identified).

For each selected ontology, `evaluate.sh`:

1. Downloads the content of its version IRI, with the same `Accept` header as the OWL API, and compares its SHA-256 checksum with the one recorded in the selection, to detect whether the version IRI now returns a different content.
2. Assesses the version IRI with the local FOOPS! service (`POST /assessOntology`).
3. Records the time of the assessment, its result (or the error returned by FOOPS!), whether FOOPS! found the ontology (`resource_found`), the size and checksum of the content of the version IRI, and whether it is the same as in the selection (`same_content`) in `source_results/assessments.csv`.

Then it sends all the assessments to the `/foopsBatchToOquoModel` method of the converter, which generates a single `oquo_model.ttl` with the module and the converted values. Each assessment carries the version IRI of the ontology and the time of the assessment. The checks in which FOOPS! ran no test have no value, so they are not converted. `evaluate.sh` warns of the ontologies whose version IRI returned a different content.

FOOPS! 0.4.0 does not assess ontologies larger than 50 MB. The selection already excludes them; if FOOPS! still rejects a file (e.g. because the version IRI now returns a larger content), the error returned by FOOPS! is recorded and the ontology is not converted.

### Results of the run of 22 December 2026

The 25 selected ontologies were assessed and converted into OQUO-compliant RDF. For all of them, FOOPS! found the ontology, and the content of the version IRI was the same as in the selection.

## Contents

| File or folder | Content |
|---|---|
| `evaluate.sh` | Script that assesses the selected ontologies with FOOPS! and converts the results into OQUO-compliant RDF. |
| `source_results/` | FOOPS! results of each ontology as returned by the service (`<acronym>.json`); the time of each assessment, its result, and the size and checksum of the content of the version IRI (`assessments.csv`); and the date, the list of ontologies, the FOOPS! service and the Docker images (`environment.txt`). |
| `oquo_compliant_results/` | The results as OQUO-compliant RDF, with the `oquo-foops` module and the converted values (`oquo_model.ttl.gz`), and the details of the conversion (`conversion.txt`): date, list of ontologies, result files with their checksums and Docker images. |

## Reproducing the results

Start FOOPS! and the converter, which also starts the instance creator (see the [main README](../../README.md#running-the-services)):

```bash
cd services
docker compose up -d --build --wait foops to-oquo-converter
cd ../AGROPORTAL_FAIR/FOOPS
```

To convert the published results again, without assessing the ontologies (only the converter is needed):

```bash
SKIP_ASSESSMENT=1 ./evaluate.sh
```

To assess the ontologies again and convert the results:

```bash
./evaluate.sh
```

By default, `evaluate.sh` uses the most recent `../agroportal_iris_<date>.csv`; another list can be given as an argument.

| Variable | Default | Description |
|---|---|---|
| `SKIP_ASSESSMENT` | `0` | Set to `1` to convert the results already in `source_results/`, without assessing the ontologies. |
| `FOOPS_TIMEOUT` | `1800` | Maximum time of each assessment, in seconds. |

Some checks of FOOPS! depend on the Web, such as the resolution of the ontology IRI, the formats in which it is served or its presence in metadata registries, so a new assessment may give different results if the servers of the ontologies or those services change.
