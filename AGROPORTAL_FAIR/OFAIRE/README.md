# O'FAIRe assessments of AgroPortal

Representation as OQUO-compliant RDF of the FAIRness assessments that [O'FAIRe](https://github.com/agroportal/fairness) produces for the ontologies of [AgroPortal](https://agroportal.eu/), according to the [FAIR quality model](../../FAIR/README.md#the-fair-quality-model).

Unlike the [O'FAIRe use case of the OQUO core](../../FAIR/OFAIRE/), which runs O'FAIRe in a local OntoPortal appliance, this use case takes the assessments that AgroPortal itself computes with its own deployment of O'FAIRe. It shows how the results of a repository in production can be integrated with OQUO and, with the FOOPS! assessments of the same versions (in preparation), combined with those of an external tool.

The results are described with the same [`oquo-ofaire`](../../FAIR/OFAIRE/oquo_module/oquo-ofaire.owl) module (`https://purl.org/oquo-ofaire`) as the O'FAIRe use case of the OQUO core.

## How the ontologies are selected and identified

O'FAIRe assesses each ontology of AgroPortal through its metadata in the repository, while FOOPS! assesses an ontology from its IRI. So that both tools assess the same thing, and so that the results identify the exact version assessed, each ontology is identified by its **version IRI** (`owl:versionIRI`), as declared in its latest submission in AgroPortal. Only the ontologies whose version IRI returns an OWL ontology are included.

`getVersionsIRIFromAgroportal.py`:

1. Lists the latest submission of every ontology of AgroPortal through its API, and saves the response (`agroportal_submissions_<date>.json`).
2. Downloads the content returned by each version IRI, with the same `Accept` header as the OWL API, and checks that it is an OWL ontology (RDF/XML, OWL/XML, Turtle, JSON-LD, OWL Functional, Manchester or OBO syntax). The result of the check and the SHA-256 checksum of the content are saved in `agroportal_iris_<date>.csv`.
3. Downloads from AgroPortal the O'FAIRe results of each ontology with a resolvable version IRI (`source_results/<acronym>.json`), and records when each one was downloaded (`source_results/downloads.csv`).
4. Lists the submissions again after the downloads. O'FAIRe always assesses the latest submission of an ontology, so an ontology whose latest submission changed during the run is recorded with the new submission, and `evaluate.sh` skips it.

`evaluate.sh` converts the downloaded results into OQUO-compliant RDF. It does not access AgroPortal, so the conversion can be repeated on the published results.

### Results of the run of 16 December 2026

| | Ontologies |
|---|---|
| Ontologies in AgroPortal | 266 |
| Without a version IRI | 185 |
| Version IRI not resolvable (HTTP 404 or 403, connection errors, not an http(s) IRI) | 37 |
| Version IRI resolvable, but not returning an OWL ontology | 12 |
| **Version IRI resolvable to an OWL ontology, with O'FAIRe results** | **32** |
| Skipped because they share their version IRI (EO and PECO, both `…/peco/releases/2025-12-02/peco.owl`) | 2 |
| **Converted into OQUO-compliant RDF** | **30** |

EO and PECO are different entries of AgroPortal, with different metadata and therefore different O'FAIRe results, but they declare the same version IRI. Since the results are identified by the version IRI, they would describe the same subject, so both are skipped.

The details of each ontology are in `agroportal_iris_20261216.csv`, and the counts of the conversion in `oquo_compliant_results/conversion.txt`.

## Differences with the version of O'FAIRe of the module

The `oquo-ofaire` module was defined for O'FAIRe at commit `24def6b`, the version run in the local OntoPortal. AgroPortal runs its own deployment of O'FAIRe, whose version it does not report, so:

- The results are attributed to the software agent of O'FAIRe (`oquo-ofaire:ofaire-software-agent`), without a version, whereas those of the O'FAIRe use case of the OQUO core are attributed to the agent of commit `24def6b`.
- In the version of AgroPortal, question I2Q7 (reuse of standard metadata vocabularies) gives fractional credits between 0 and 5 (e.g. 3.44), whereas the module, following commit `24def6b`, defines only two levels (0 and 5 credits). These values are kept as reported by O'FAIRe, but they are not converted to the percentage scale of the FAIR quality model: 29 of the 30 ontologies have a fractional value. All the other questions match the levels of the module.

`evaluate.sh` warns of questions of the results that the module does not define, and the values without conversion can be counted in the results, so changes in the service are detected rather than silently converted.

## Contents

| File or folder | Content |
|---|---|
| `getVersionsIRIFromAgroportal.py` | Script that selects the ontologies and downloads their O'FAIRe results from AgroPortal (see above). |
| `requirements.txt` | Python packages needed by `getVersionsIRIFromAgroportal.py`. |
| `agroportal_submissions_<date>.json` | Latest submission of every ontology, as returned by the AgroPortal API. |
| `agroportal_iris_<date>.csv` | One row per ontology: acronym, submission, URI, version IRI, version, whether the version IRI returns an OWL ontology, the format or the error, and the SHA-256 checksum of the content returned. |
| `source_results/` | O'FAIRe results of each ontology as returned by AgroPortal (`<acronym>.json`), the time of each download and the submission assessed (`downloads.csv`), and the date, services and versions of the run (`environment.txt`). |
| `evaluate.sh` | Script that converts the O'FAIRe results into OQUO-compliant RDF. |
| `oquo_compliant_results/` | The results as OQUO-compliant RDF, with the `oquo-ofaire` module and the converted values (`oquo_model.ttl`), and the details of the conversion (`conversion.txt`): date, inputs with their checksums and Docker images. |

## Reproducing the results

### Converting the published results

Start the converter, which also starts the instance creator (see the [main README](../../README.md#running-the-services)), and run `evaluate.sh` from this folder:

```bash
cd services
docker compose up -d --build --wait to-oquo-converter
cd ../AGROPORTAL_FAIR/OFAIRE
./evaluate.sh
```

By default, `evaluate.sh` uses the most recent `agroportal_iris_<date>.csv`; another list can be given as an argument. It sends all the assessments to the `/ofaireBatchToOquoModel` method of the converter, which generates a single `oquo_model.ttl` with the module and the converted values. Each assessment carries the version IRI of the ontology and the time of its download, which is the time of the assessment in the results. The version of O'FAIRe can be given in the `OFAIRE_AGENT_VERSION` environment variable; by default, there is none.

The script skips the ontologies without results, with failed results, whose submission changed during the download, or that share their version IRI with another one, and prints a summary.

### Downloading new results

```bash
pip install -r requirements.txt
AGROPORTAL_API_KEY=<your key> python3 getVersionsIRIFromAgroportal.py
./evaluate.sh
```

An [AgroPortal account](https://agroportal.eu/accounts/new) is needed to obtain an API key. The key is read from the `AGROPORTAL_API_KEY` environment variable; do not write it in the script.

A new download gives different results: AgroPortal changes its ontologies and metadata, the version IRIs may stop resolving, and the O'FAIRe service may change. The published files record what was assessed and when, and the checksums of the content of each version IRI allow checking whether it has changed, for example before assessing the same versions with FOOPS!.
