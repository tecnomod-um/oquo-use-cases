# FAIRness of the AgroPortal ontologies

Use case of OQUO based on the [FAIR quality model](../OQUO_EVALUATION/README.md#the-fair-quality-model), in which ontologies of the [AgroPortal](https://agroportal.eu/) repository are assessed with two FAIR assessment tools and their results are represented as OQUO-compliant RDF.

The [evaluation of the OQUO core](../OQUO_EVALUATION/) assesses a single ontology with tools run locally. This use case applies the same modules to the ontologies of a repository in production: AgroPortal assesses its ontologies with its own deployment of O'FAIRe, and an external tool, FOOPS!, assesses the same versions. Represented with OQUO, the results of both tools can be queried and combined in the same way for all the ontologies.

## Use cases

| Folder | Framework | OQUO module | Evaluated ontologies |
|---|---|---|---|
| [`OFAIRE/`](OFAIRE/) | [O'FAIRe](https://github.com/agroportal/fairness), as deployed in AgroPortal | [`oquo-ofaire`](../modules/oquo-ofaire.owl) (`https://purl.org/oquo-ofaire`) | The selected ontologies (see below) |
| [`FOOPS/`](FOOPS/) | [FOOPS!](https://w3id.org/foops/) 0.4.0, run locally | [`oquo-foops`](../modules/oquo-foops.owl) (`https://purl.org/oquo-foops`) | The same ontologies, by the same version IRIs |

The modules are the same as in the evaluation of the OQUO core, and are in the [`modules`](../modules/) folder.

## How the ontologies are selected and identified

O'FAIRe assesses each ontology of AgroPortal through its metadata in the repository, while FOOPS! assesses an ontology from its IRI. So that both tools assess the same thing, and so that the results identify the exact version assessed, each ontology is identified by its **version IRI** (`owl:versionIRI`), as declared in its latest submission in AgroPortal. The converter receives this IRI as the assessed ontology, so the results of both tools describe the same subject.

`selectOntologiesFromAgroportal.py` lists the latest submission of every ontology of AgroPortal through its API and selects an ontology if:

1. its latest submission declares a version IRI;
2. the version IRI returns an OWL ontology (RDF/XML, OWL/XML, Turtle, JSON-LD, OWL Functional, Manchester or OBO syntax), when requested with the same `Accept` header as the OWL API;
3. the content is not larger than 50 MB, the largest file that FOOPS! 0.4.0 assesses (a limit fixed in its code, `MAX_ONTOLOGY_SIZE`, which cannot be configured); the download stops beyond that size;
4. no other ontology of AgroPortal declares the same version IRI: the results of both would be identified by the same IRI, and would describe the same subject.

The selection is the input of both use cases, which assess exactly the same list. The `evaluate.sh` scripts of [`OFAIRE/`](OFAIRE/) and [`FOOPS/`](FOOPS/) obtain the assessments of the selected ontologies; see their READMEs.

### Selection of 22 December 2026

| | Ontologies |
|---|---|
| Ontologies in AgroPortal | 267 |
| Without a version IRI | 185 |
| Version IRI not resolvable (HTTP 404, 403 or 503, connection errors or timeouts, not an http(s) IRI) | 37 |
| Version IRI resolvable, but not returning an OWL ontology (HTML pages) | 13 |
| Larger than 50 MB | 5 |
| Sharing their version IRI (EO and PECO, both `…/peco/releases/2025-12-02/peco.owl`) | 2 |
| **Selected** | **25** |

EO and PECO are different entries of AgroPortal, with different metadata and therefore different O'FAIRe results, but they declare the same version IRI, so both are excluded.

The selection changes as AgroPortal and the ontologies change. For instance, ECTO was selected on 17 December 2026, but a new submission uploaded to AgroPortal afterwards declares the version IRI of a new release (`…/ecto/releases/2026-12-18/ecto.owl`), which did not resolve on 22 December (HTTP 404), so it is not selected on 22 December. Since O'FAIRe always assesses the latest submission, the assessment of the previous version could no longer be obtained either.

The details of each ontology are in `agroportal_iris_20261222.csv`.

## Contents

| File or folder | Content |
|---|---|
| `selectOntologiesFromAgroportal.py` | Script that selects the ontologies (see above). |
| `requirements.txt` | Python packages needed by `selectOntologiesFromAgroportal.py`. |
| `agroportal_submissions_<date>.json` | Latest submission of every ontology, as returned by the AgroPortal API. |
| `agroportal_iris_<date>.csv` | One row per ontology: acronym, submission, URI, version IRI, version, whether the version IRI returns an OWL ontology, the format or the error (`detail`), size and SHA-256 checksum of the content returned, whether the ontology is selected (`selected`) and, if not, why (`reason`). |
| `agroportal_environment_<date>.txt` | Date of the selection, AgroPortal API, number of ontologies and of selected ones, maximum size, and versions of Python and of its packages. |
| [`OFAIRE/`](OFAIRE/) | O'FAIRe assessments of the selected ontologies, as computed by AgroPortal. |
| [`FOOPS/`](FOOPS/) | FOOPS! assessments of the selected ontologies. |

## Reproducing the results

### Converting the published results

The published assessments can be converted again into OQUO-compliant RDF without accessing AgroPortal or assessing the ontologies again. Start the converter (see the [main README](../README.md#running-the-services)) and run each `evaluate.sh` with `SKIP_ASSESSMENT=1`:

```bash
cd services
docker compose up -d --build --wait to-oquo-converter
cd ../AGROPORTAL_FAIR
(cd OFAIRE && SKIP_ASSESSMENT=1 ./evaluate.sh)
(cd FOOPS && SKIP_ASSESSMENT=1 ./evaluate.sh)
```

### Assessing the selected ontologies again

Without `SKIP_ASSESSMENT`, each `evaluate.sh` assesses again the ontologies of the most recent `agroportal_iris_<date>.csv` (another list can be given as an argument). FOOPS! needs its service; see [`FOOPS/`](FOOPS/README.md). Both use cases are also run by [`evaluate_all.sh`](../README.md#running-all-the-use-cases).

### Selecting the ontologies again

```bash
pip install -r requirements.txt
AGROPORTAL_API_KEY=<your key> python3 selectOntologiesFromAgroportal.py
```

An [AgroPortal account](https://agroportal.eu/accounts/new) is needed to obtain an API key. The key is read from the `AGROPORTAL_API_KEY` environment variable; do not write it in the script.

A new selection gives a new list: AgroPortal changes its ontologies and metadata, and version IRIs may stop resolving or return different content. The published files record what was selected and when, and the checksum of the content of each version IRI allows checking whether it has changed; the FOOPS! use case checks it before each assessment.
