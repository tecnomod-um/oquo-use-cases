# O'FAIRe assessments of AgroPortal

Representation as OQUO-compliant RDF of the FAIRness assessments that [O'FAIRe](https://github.com/agroportal/fairness) produces for the ontologies of [AgroPortal](https://agroportal.eu/), according to the [FAIR quality model](../../OQUO_EVALUATION/README.md#the-fair-quality-model).

Unlike the [evaluation of the OQUO core with O'FAIRe](../../OQUO_EVALUATION/OFAIRE/), which runs O'FAIRe in a local OntoPortal appliance, this use case takes the assessments that AgroPortal itself computes with its own deployment of O'FAIRe. It shows how the results of a repository in production can be integrated with OQUO and, with the [FOOPS! assessments](../FOOPS/) of the same versions, combined with those of an external tool.

The results are described with the same [`oquo-ofaire`](../../modules/oquo-ofaire.owl) module (`https://purl.org/oquo-ofaire`) as the evaluation of the OQUO core with O'FAIRe.

## How the assessments are obtained

The assessed ontologies are those selected in `../agroportal_iris_<date>.csv` (`selected=true`), each one identified by its version IRI; see [how the ontologies are selected](../README.md#how-the-ontologies-are-selected-and-identified).

For each selected ontology, `evaluate.sh`:

1. Downloads its O'FAIRe assessment from the O'FAIRe service of AgroPortal (`https://services.agroportal.eu/ofaire/?portal=agroportal&ontologies=<acronym>`). The service does not always answer in UTF-8, so the response is decoded as UTF-8, Windows-1252 or Latin-1, and saved as UTF-8 JSON. Failed downloads are retried twice; if they still fail, the response of the service is kept in `source_results/errors/<acronym>.txt`.
2. Checks that the assessment is of the selected version. O'FAIRe always assesses the latest submission of an ontology, and reports its version IRI in question F1Q4 (`owl:versionIRI`). If it is not the selected version IRI, for example because a new submission was uploaded after the selection, the assessment is discarded and recorded as `another version assessed`.
3. Records the time of the download, the result, the version IRI assessed and the SHA-256 checksum of the file in `source_results/downloads.csv`.

Then it sends all the assessments to the `/ofaireBatchToOquoModel` method of the converter, which generates a single `oquo_model.ttl` with the module and the converted values. Each assessment carries the version IRI of the ontology and the time of its download, which is the time of the assessment in the results. `evaluate.sh` warns of questions of the results that the module does not define.

### Results of the run of 22 December 2026

The assessments of the 25 selected ontologies were downloaded, all of them of the selected version, and converted into OQUO-compliant RDF.

## Differences with the version of O'FAIRe of the module

The `oquo-ofaire` module was defined for O'FAIRe at commit `24def6b`, the version run in the local OntoPortal. AgroPortal runs its own deployment of O'FAIRe, whose version it does not report, so:

- The results are attributed to the software agent of O'FAIRe (`oquo-ofaire:ofaire-software-agent`), without a version, whereas those of the evaluation of the OQUO core are attributed to the agent of commit `24def6b`. A version can be given in the `OFAIRE_AGENT_VERSION` environment variable.
- In the version of AgroPortal, question I2Q7 (reuse of standard metadata vocabularies) gives fractional credits between 0 and 5 (e.g. 3.44), whereas the module, following commit `24def6b`, defines only two levels (0 and 5 credits). These values are kept as reported by O'FAIRe, but they are not converted to the percentage scale of the FAIR quality model: 24 of the 25 ontologies have a fractional value. All the other questions match the levels of the module.

The warnings of `evaluate.sh` and the values without conversion in the results make changes in the service detectable, rather than silently converted.

## Contents

| File or folder | Content |
|---|---|
| `evaluate.sh` | Script that downloads the O'FAIRe assessments of the selected ontologies and converts them into OQUO-compliant RDF. |
| `source_results/` | O'FAIRe results of each ontology as returned by AgroPortal (`<acronym>.json`); the time of each download, its result, the version IRI assessed and the checksum of the file (`downloads.csv`); the date, the list of ontologies and the O'FAIRe service (`environment.txt`); and, if any download failed, the response of the service (`errors/`). |
| `oquo_compliant_results/` | The results as OQUO-compliant RDF, with the `oquo-ofaire` module and the converted values (`oquo_model.ttl.gz`), and the details of the conversion (`conversion.txt`): date, list of ontologies, result files with their checksums and Docker images. |

## Reproducing the results

Start the converter, which also starts the instance creator (see the [main README](../../README.md#running-the-services)):

```bash
cd services
docker compose up -d --build --wait to-oquo-converter
cd ../AGROPORTAL_FAIR/OFAIRE
```

To convert the published results again, without accessing AgroPortal:

```bash
SKIP_ASSESSMENT=1 ./evaluate.sh
```

To download the assessments again and convert them:

```bash
./evaluate.sh
```

By default, `evaluate.sh` uses the most recent `../agroportal_iris_<date>.csv`; another list can be given as an argument.

| Variable | Default | Description |
|---|---|---|
| `SKIP_ASSESSMENT` | `0` | Set to `1` to convert the results already in `source_results/`, without downloading them. |
| `OFAIRE_AGENT_VERSION` | (empty) | Version of O'FAIRe to which the results are attributed. |
| `OFAIRE_URL` | `https://services.agroportal.eu/ofaire/` | O'FAIRe service from which the assessments are downloaded. |

A new download gives the assessments that AgroPortal computes at that moment: the metadata of the ontologies and the O'FAIRe service may have changed, and the ontologies with a new submission are discarded, since O'FAIRe no longer assesses the selected version.
