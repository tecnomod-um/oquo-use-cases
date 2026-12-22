# Tools

Command-line tools of the frameworks that are not run as [services](../services/), used by several use cases. They are kept in the repository, with the versions used to obtain the published results, so that the evaluations can be repeated without downloading them.

| Folder | Content | Used by |
|---|---|---|
| [`oquare/`](oquare/) | `oquare-versions-0.0.13.jar`, the command-line tool of [OQuaRE](https://github.com/tecnomod-um/oquare), and `run_oquare.sh`, which evaluates an ontology with it and applies the `oquo-oquare` module to the results. | [`OQUO_EVALUATION/OQUARE`](../OQUO_EVALUATION/OQUARE/), [`D3FEND/OQUARE`](../D3FEND/OQUARE/) |
| [`huron/`](huron/) | `huron-0.0.16.jar`, the command-line tool of [HURON](https://github.com/tecnomod-um/huron), and `run_huron.sh`, which evaluates an ontology with it and applies the `oquo-huron` module to the results. | [`OQUO_EVALUATION/HURON`](../OQUO_EVALUATION/HURON/), [`D3FEND/HURON`](../D3FEND/HURON/) |
| [`kgheartbeat/`](kgheartbeat/) | `KGHeartBeat-2.0/`, the code of the 2.0 release of [KGHeartBeat](https://github.com/isislab-unisa/KGHeartbeat), as published in its GitHub repository, and `requirements.txt`, with the versions of the Python packages with which it is run. | [`MONARCH_KG/KGHEARTBEAT`](../MONARCH_KG/KGHEARTBEAT/) |

The `run_*.sh` scripts are called by the `evaluate.sh` script of each use case, which gives them the ontology to evaluate and the folder where the results are saved:

```bash
tools/oquare/run_oquare.sh <ontology IRI> <use case folder>
tools/huron/run_huron.sh <ontology IRI> <use case folder> [properties file]
```

The properties file of HURON is a JSON file with the annotation properties that it considers names, synonyms and descriptions (`{"names": [...], "synonyms": [...], "descriptions": [...]}`); HURON records the properties used in its results. Both scripts download the ontology, run the jar with the local Java or, if it is not installed, in a Docker container (`JAVA_IMAGE`, `eclipse-temurin:17-jre` fixed by its digest), and send the results to the `/applyModel` method of the `oquo-instance-creator` service. Another jar can be given in `OQUARE_JAR` or `HURON_JAR`, and the memory in `OQUARE_MEMORY` (12 GB by default) or `HURON_MEMORY` (8 GB). The modules are applied by their version IRIs (`https://purl.org/oquo-oquare/v2.0.2` and `https://purl.org/oquo-huron/v2.0.3`), so that the results do not change when a new version is published; another version can be given in `OQUARE_MODULE_IRI` or `HURON_MODULE_IRI`.

KGHeartBeat is distributed under its own license; see [`kgheartbeat/KGHeartBeat-2.0/LICENSE`](kgheartbeat/KGHeartBeat-2.0/LICENSE). It is not modified: the fix that its use case needs is applied to a temporary copy (see [`MONARCH_KG/KGHEARTBEAT`](../MONARCH_KG/KGHEARTBEAT/README.md)).
