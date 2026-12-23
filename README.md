# OQUO use cases

Use cases, examples and supporting services for the [Ontology QUality Ontology (OQUO)](https://github.com/tecnomod-um/oquo).

OQUO is a framework-agnostic ontology for describing **quality models** (quality characteristics, subcharacteristics, metrics and measurement scales) and the **results of quality evaluations** (observations, measured values, scale conversions and detected issues). Its modular design separates a common core from the quality models and from the modules that integrate concrete evaluation frameworks, so that the outputs of independently developed tools can be represented, compared and aggregated within a single model.

This repository shows OQUO in practice. It gathers complete, reproducible examples in which real ontologies and knowledge graphs are evaluated with existing quality frameworks and the results are represented as OQUO-compliant RDF.

## Purpose

The repository aims to:

- **Illustrate how OQUO is used** with different quality models and evaluation frameworks, from the definition of metrics and scales to the representation of evaluation results.
- **Show how a new framework is integrated** by extending OQUO with a module that defines its metrics, raw scales, scale conversions, issue types and software agent, and by converting its native output into OQUO-compliant RDF.
- **Provide reproducible material** for the publications about OQUO, including the outputs of the tools, the generated RDF and the services used to produce it.

## Structure

```
oquo-use-cases/
├── services/                       services to run the evaluation and conversion pipeline
│   ├── docker-compose.yml
│   ├── .env                        ports on which the services are exposed
│   ├── foops/                      FOOPS! server
│   ├── ontoportal/                 OntoPortal appliance with O'FAIRe
│   ├── to-oquo-converter/          converters of the results of the frameworks to OQUO
│   └── oquo-instance-creator-endpoint/
├── tools/                          command-line tools used by several use cases
│   ├── oquare/                     OQuaRE jar and run_oquare.sh
│   ├── huron/                      HURON jar and run_huron.sh
│   └── kgheartbeat/                code of the 2.0 release of KGHeartBeat and its requirements.txt
├── modules/                        OQUO modules defined in this repository
│   ├── oquo-foops.owl
│   ├── oquo-ofaire.owl
│   └── oquo-kgheartbeat.owl
├── OQUO_EVALUATION/                evaluation of the OQUO core (OQuaRE and FAIR quality models)
│   ├── OQUARE/
│   │   ├── evaluate.sh
│   │   ├── source_results/
│   │   └── oquo_compliant_results/
│   ├── HURON/
│   │   ├── evaluate.sh
│   │   ├── huron_properties.json   annotation properties considered by HURON
│   │   ├── source_results/
│   │   └── oquo_compliant_results/
│   ├── FOOPS/
│   │   ├── evaluate.sh
│   │   ├── source_results/
│   │   └── oquo_compliant_results/
│   └── OFAIRE/
│       ├── ontoportal_data/        ontologies loaded in OntoPortal to be assessed
│       ├── evaluate.sh
│       ├── source_results/
│       └── oquo_compliant_results/
├── D3FEND/                         quality of the D3FEND ontology (OQuaRE quality model)
│   ├── OQUARE/
│   └── HURON/                      with huron_properties.json, which adds the properties of D3FEND
├── AGROPORTAL_FAIR/                FAIRness of the AgroPortal ontologies (FAIR quality model)
│   ├── selectOntologiesFromAgroportal.py   selects the ontologies assessed by both tools
│   ├── requirements.txt                    Python packages of the selection script
│   ├── agroportal_iris_<date>.csv          version IRIs and whether each ontology is selected
│   ├── OFAIRE/                             O'FAIRe assessments computed by AgroPortal
│   └── FOOPS/                              FOOPS! assessments of the same versions
├── MONARCH_KG/                     quality of the Monarch knowledge graph (OQuaRE-KG quality model)
│   ├── OQUARE-KG/
│   │   ├── requirements.txt        versions of the Python packages of OQuaRE-KG
│   │   └── …
│   └── KGHEARTBEAT/
├── evaluate_all.sh                 runs all the use cases and validates their results
├── clean_results.sh                removes the results of the use cases before a new run
├── compress_results.sh             compresses the Turtle files of the results with gzip
├── shacl_validation.sh             validation of the OQUO-compliant results with the SHACL shapes of OQUO
├── load_graphdb.sh                 deploys a graphdb database using docker and loads the resulting turtle files from each use case
├── LICENSE
└── README.md
```

### Evaluation of OQUO, use cases and frameworks

The repository is organised by evaluated resource. [`OQUO_EVALUATION`](OQUO_EVALUATION/README.md) evaluates the OQUO core itself, and each use case folder ([`D3FEND`](D3FEND/README.md), [`AGROPORTAL_FAIR`](AGROPORTAL_FAIR/README.md), [`MONARCH_KG`](MONARCH_KG/README.md)) evaluates another resource. Each of them contains one folder per evaluation framework, and every framework folder follows the same structure:

| File or folder | Content |
|---|---|
| `README.md` | Description of the evaluation and how to reproduce it (in D3FEND, in the README of the use case). |
| `evaluate.sh` | Script that evaluates the ontology or knowledge graph with the framework and generates the OQUO-compliant results. |
| `source_results/` | Results of the evaluations as originally returned by the framework (JSON, Turtle or CSV), and the versions of the tools used to obtain them (`environment.txt`). |
| `oquo_compliant_results/` | The results in `source_results/` expressed as OQUO-compliant RDF, together with the OQUO module of the framework and the values converted to the scale of the quality model (`oquo_model.ttl.gz`). |

The Turtle files of the results (`oquo_model.ttl`, and the results of the frameworks in Turtle) are published compressed with gzip (`*.ttl.gz`), since some of them are larger than the 100 MB that GitHub accepts for a file (see [Compressed results](#compressed-results)).

The software that several use cases share is kept apart from them: the services in [`services`](services/), the command-line tools of OQuaRE, HURON and KGHeartBeat in [`tools`](tools/README.md), and the OQUO modules defined in this repository (FOOPS!, O'FAIRe and KGHeartBeat) in [`modules`](modules/README.md). A module defines the metrics of a framework and their association with the characteristics of the quality model, their raw scales, the conversions from the raw scales into the scale of the quality model, the issue types and the software agent of the framework.

The quality models of ontologies (`oquo-fair-qm`, `oquo-oquare-qm`) are maintained in the [oquo](https://github.com/tecnomod-um/oquo) repository together with the OQUO core, and the OQuaRE-KG quality model (`oquo-oquarekg-qm`) in the [oquare-kg](https://github.com/tecnomod-um/oquare-kg) repository. They are imported by the framework modules through their persistent URLs (PURLs). Frameworks that already provide their own OQUO module, such as [HURON](https://github.com/tecnomod-um/huron), [OQuaRE](https://github.com/tecnomod-um/oquare) and [OQuaRE-KG](https://github.com/tecnomod-um/oquare-kg), maintain it in their repositories, so it is not copied here. See [How to use OQUO](https://github.com/tecnomod-um/oquo#how-to-use-oquo) for what each kind of module contains.

#### Evaluations

| Folder | Quality model | Framework | OQUO module | Evaluated resource |
|---|---|---|---|---|
| `OQUO_EVALUATION/OQUARE` | OQuaRE ([`oquo-oquare-qm`](https://purl.org/oquo-oquare-qm)) | [OQuaRE](https://github.com/tecnomod-um/oquare) metrics 0.0.13 | [`oquo-oquare`](https://purl.org/oquo-oquare) (https://purl.org/oquo-oquare) | OQUO core |
| `OQUO_EVALUATION/HURON` | OQuaRE ([`oquo-oquare-qm`](https://purl.org/oquo-oquare-qm)) | [HURON](https://github.com/tecnomod-um/huron) 0.0.16 | [`oquo-huron`](https://purl.org/oquo-huron) (https://purl.org/oquo-huron) | OQUO core |
| `OQUO_EVALUATION/FOOPS` | FAIR ([`oquo-fair-qm`](https://purl.org/oquo-fair-qm)) | [FOOPS!](https://w3id.org/foops/) 0.4.0 | [`oquo-foops`](modules/oquo-foops.owl) (https://purl.org/oquo-foops) | OQUO core |
| `OQUO_EVALUATION/OFAIRE` | FAIR ([`oquo-fair-qm`](https://purl.org/oquo-fair-qm)) | [O'FAIRe](https://github.com/agroportal/fairness) (commit `24def6b`) | [`oquo-ofaire`](modules/oquo-ofaire.owl) (https://purl.org/oquo-ofaire) | OQUO core |
| `D3FEND/OQUARE` | OQuaRE ([`oquo-oquare-qm`](https://purl.org/oquo-oquare-qm)) | [OQuaRE](https://github.com/tecnomod-um/oquare) metrics 0.0.13 | [`oquo-oquare`](https://purl.org/oquo-oquare) (https://purl.org/oquo-oquare) | D3FEND 1.6.0 |
| `D3FEND/HURON` | OQuaRE ([`oquo-oquare-qm`](https://purl.org/oquo-oquare-qm)) | [HURON](https://github.com/tecnomod-um/huron) 0.0.16 | [`oquo-huron`](https://purl.org/oquo-huron) (https://purl.org/oquo-huron) | D3FEND 1.6.0 |
| `AGROPORTAL_FAIR/OFAIRE` | FAIR ([`oquo-fair-qm`](https://purl.org/oquo-fair-qm)) | [O'FAIRe](https://github.com/agroportal/fairness), as deployed in AgroPortal | [`oquo-ofaire`](modules/oquo-ofaire.owl) (https://purl.org/oquo-ofaire) | 25 ontologies of [AgroPortal](https://agroportal.eu/), by their version IRIs |
| `AGROPORTAL_FAIR/FOOPS` | FAIR ([`oquo-fair-qm`](https://purl.org/oquo-fair-qm)) | [FOOPS!](https://w3id.org/foops/) 0.4.0 | [`oquo-foops`](modules/oquo-foops.owl) (https://purl.org/oquo-foops) | The same 25 ontologies of AgroPortal |
| `MONARCH_KG/OQUARE-KG` | OQuaRE-KG ([`oquo-oquarekg-qm`](https://purl.org/oquo-oquarekg-qm)) | [OQuaRE-KG](https://github.com/tecnomod-um/oquare-kg) 0.1.1 | [`oquo-oquarekg`](https://purl.org/oquo-oquarekg) (https://purl.org/oquo-oquarekg) | Monarch `pheno` knowledge graph |
| `MONARCH_KG/KGHEARTBEAT` | OQuaRE-KG ([`oquo-oquarekg-qm`](https://purl.org/oquo-oquarekg-qm)) | [KGHeartBeat](https://github.com/isislab-unisa/KGHeartbeat) 2.0 | [`oquo-kgheartbeat`](modules/oquo-kgheartbeat.owl) (https://purl.org/oquo-kgheartbeat) | Monarch `pheno` knowledge graph |

The two FAIR frameworks assess the FAIRness of ontologies in different ways: FOOPS! runs tests on the ontology and its metadata, and reports the proportion of tests passed by each check; O'FAIRe answers questions about the metadata of an ontology stored in an OntoPortal repository, and gives credits to each answer. Both modules convert their raw scales into the percentage scale of the FAIR quality model (`oquo-fair-qm:PercentageScale`), so that their results can be compared characteristic by characteristic.

The two OQuaRE frameworks measure different aspects of an ontology: HURON assesses its human readability (names, descriptions, synonyms, lexical regularities and systematic naming of its labels), and OQuaRE measures its structure with metrics adapted from software engineering (depth of the subsumption hierarchy, lack of cohesion in methods, tangledness…). Both modules convert their raw scales into the five categories of the OQuaRE quality model (`oquo-oquare-qm:OquareFiveCategoriesScale`), so that their results can be compared and aggregated characteristic by characteristic.

The two OQuaRE-KG frameworks evaluate knowledge graphs: OQuaRE-KG evaluates an RDF file, with metrics of the content of the graph (names, descriptions and synonyms of its instances, types, reuse of vocabularies, provenance, licences) and of the dereferenceability of its URIs; KGHeartBeat evaluates a graph through its SPARQL endpoint, with metrics that follow the quality dimensions of Linked Data (accuracy, consistency, conciseness, interlinking, understandability…). Both modules convert their raw scales into the five categories of the OQuaRE-KG quality model (`oquo-oquarekg-qm:OquareKGFiveCategoriesScale`). The `oquo-kgheartbeat` module was defined for the evaluation of OQUO, as an example of how a framework can be added under an existing quality model, and is not endorsed by the authors of KGHeartBeat. Both frameworks evaluate the same graph, the `pheno` subset of the Monarch knowledge graph, identified by a persistent, versioned IRI (`https://purl.org/oquo-oquarekg/graphs/monarch-pheno/v1.0.0`).

The AgroPortal use cases apply the FAIR modules to the ontologies of a repository in production. Each ontology is identified by its version IRI, and is selected if its version IRI returns an OWL ontology of at most 50 MB (the largest that FOOPS! assesses) not shared with another ontology. The O'FAIRe assessments are those that AgroPortal computes with its own deployment of O'FAIRe, and FOOPS! assesses the same version IRIs, so the results of both tools describe the same versions. See [`AGROPORTAL_FAIR`](AGROPORTAL_FAIR/README.md).

The D3FEND use case applies the OQuaRE and HURON modules to an ontology of a domain different from the others, cybersecurity. HURON is run with the annotation properties that D3FEND uses for names, synonyms and descriptions, besides its default ones. See [`D3FEND`](D3FEND/README.md).

See the README of the evaluation of OQUO ([`OQUO_EVALUATION`](OQUO_EVALUATION/README.md)), of each use case and of each framework folder for the details.

### Services

The `services` folder contains the services needed to evaluate an ontology or a knowledge graph and obtain its results as OQUO-compliant RDF. All of them are packaged as Docker images and can be started together with Docker Compose. HURON and OQuaRE are not services: they are run with their command-line tools, included in [`tools`](tools/README.md), and only need the `oquo-instance-creator` service. OQuaRE-KG and KGHeartBeat are not services either: their `evaluate.sh` scripts run them in Docker containers (KGHeartBeat, together with the SPARQL endpoint it evaluates), and only need the `to-oquo-converter` service.

| Service | Default port | Endpoints | Description |
|---|---|---|---|
| `foops` | 8002 | `POST /assessOntology` | [FOOPS!](https://github.com/oeg-upm/fair_ontologies) server (version 0.4.0), which assesses the FAIRness of an ontology and returns the results as JSON. |
| OntoPortal (`api`, `fairness`…) | 9393 | `GET /ofaire?ontologies=<ACRONYM>&sync` | [OntoPortal](https://ontoportal.org/) appliance with [O'FAIRe](https://github.com/agroportal/fairness), which assesses the FAIRness of the ontologies loaded in it and returns the results as JSON. See [`services/ontoportal`](services/ontoportal/README.md). |
| `to-oquo-converter` | 8001 | `POST /foopsToOquo`, `POST /foopsToOquoModel`, `POST /ofaireToOquo`, `POST /ofaireToOquoModel`, `POST /ofaireBatchToOquoModel`, `POST /foopsBatchToOquoModel`, `POST /oquarekgToOquo`, `POST /oquarekgToOquoModel`, `POST /kgheartbeatToOquo`, `POST /kgheartbeatToOquoModel` | REST service that receives the results returned by a framework (JSON for FOOPS! and O'FAIRe, CSV for OQuaRE-KG and KGHeartBeat) and returns them as OQUO-compliant RDF (Turtle), according to the OQUO module of the framework. It relies on the `oquo-instance-creator` service to generate the RDF. |
| `oquo-instance-creator` | 8000 | `POST /toOquoObservation`, `POST /toOquoModel`, `POST /applyModel` | [REST service](https://github.com/tecnomod-um/oquo-instance-creator-endpoint) (version 0.0.7) that turns descriptions of measured values into OQUO-compliant RDF, and adds an OQUO module and the values converted by its scale conversions to OQUO-compliant RDF (`/applyModel`). |

For each framework, the converter offers two methods:

- **`/<framework>ToOquo`** returns the results as OQUO observations, each one with its value on the raw scale of its metric.
- **`/<framework>ToOquoModel`** also returns the OQUO module of the framework, together with the ontologies it imports (the quality model and the OQUO core), and the values converted to the scale of the quality model by the scale conversions of the module. The result is self-contained: it can be queried with SPARQL without loading any other ontology. The module can be changed with the `modelIRI` parameter; by default, it is the version of the module of the framework used in the use cases, given by its version IRI (`https://purl.org/oquo-foops/v1.0.0`, `oquo-ofaire/v1.0.0`, `oquo-oquarekg/v1.0.0` or `oquo-kgheartbeat/v1.0.0`), so that the results do not change when a new version of a module is published.

FOOPS! and O'FAIRe report the IRI of the evaluated ontology in their results. OQuaRE-KG and KGHeartBeat do not identify the evaluated graph by an IRI (they use the name of its file and the URL of its SPARQL endpoint, respectively), so their converters require the IRI of the graph in the `graphIRI` parameter, preferably its version IRI. The evaluated ontologies are typed as `owl:Ontology` and the evaluated graphs as `void:Dataset`.

The results are attributed to the software agent of the version of the framework used (e.g. FOOPS! 0.4.0 or O'FAIRe at commit `24def6b`), which is linked with `dcterms:isVersionOf` to the software agent of the framework defined in its module (e.g. `oquo-foops:foops-software-agent`), following the [provenance model](https://github.com/tecnomod-um/oquo#provenance) of OQUO. The version of O'FAIRe is not in its results, so it is given in the `agentVersion` parameter of the converter; without it, as for the assessments of AgroPortal, whose version is unknown, the results are attributed to the agent of O'FAIRe with no version.

For FOOPS! and O'FAIRe, the converter also offers `/foopsBatchToOquoModel` and `/ofaireBatchToOquoModel`, which receive several assessments, each with the IRI of the assessed ontology and the time of the assessment, and return them in a single RDF document with the module, as in the [AgroPortal use cases](AGROPORTAL_FAIR/README.md). The other FOOPS! and O'FAIRe methods also accept the IRI of the assessed ontology (`ontologyIRI`), which replaces the one in the results, and the time of the assessment (`timestamp`); by default, it is the time of the conversion.

The evaluation pipelines are:

```
 FOOPS!
 ontology URI ──▶ foops ──JSON──▶ to-oquo-converter ──▶ oquo-instance-creator
                                   (/foopsToOquo…)              │
                                                                └──▶ OQUO-compliant RDF (Turtle)

 O'FAIRe
 ontology ──▶ OntoPortal (loaded at start) ──JSON──▶ to-oquo-converter ──▶ oquo-instance-creator
              /ofaire                               (/ofaireToOquo…)             │
                                                                                 └──▶ OQUO-compliant RDF (Turtle)

 HURON, OQuaRE
 ontology file ──▶ command-line tool ──OQUO RDF (raw values)──▶ oquo-instance-creator
                                                                (/applyModel)   │
                                                                                └──▶ OQUO-compliant RDF (Turtle)

 OQuaRE-KG
 graph file ──▶ oquarekg-evaluate ──CSV──▶ to-oquo-converter ──▶ oquo-instance-creator
                (Docker container)          (/oquarekgToOquo…,           │
                                             graphIRI)                   └──▶ OQUO-compliant RDF (Turtle)

 KGHeartBeat
 graph file ──▶ Virtuoso ──SPARQL──▶ KGHeartBeat ──CSV──▶ to-oquo-converter ──▶ oquo-instance-creator
                (Docker containers, started by evaluate.sh)   (/kgheartbeatToOquo…,        │
                                                               graphIRI)                   └──▶ OQUO-compliant RDF (Turtle)
```

#### Running the services

Requirements:

- [Docker](https://docs.docker.com/get-docker/) with Docker Compose 2.24 or later.
- At least 8 GB of RAM available for Docker, for OntoPortal.

```bash
cd services
docker compose up -d --build --wait
```

The first start builds the images, and loads and processes in OntoPortal the ontologies described in `OQUO_EVALUATION/OFAIRE/ontoportal_data/`, which can take several minutes. `--wait` returns once all the services are ready.

To start only some of the services, give their names. For example, HURON and OQuaRE only need the instance creator, and OQuaRE-KG and KGHeartBeat the converter (which also starts the instance creator), and both can be started without OntoPortal:

```bash
docker compose up -d --build --wait oquo-instance-creator
docker compose up -d --build --wait to-oquo-converter
```

See [`services/ontoportal`](services/ontoportal/README.md) for how to add ontologies to OntoPortal and other options of the appliance.

The ports on which the services are exposed are defined in the `services/.env` file:

```dotenv
OQUO_INSTANCE_CREATOR_PORT=8000
TO_OQUO_CONVERTER_PORT=8001
FOOPS_PORT=8002
```

and the port of the OntoPortal API in `services/ontoportal/ontoportal.env` (`NGINX_API_PORT`, 9393 by default).

Changing these values only changes the ports published on the host. Inside the Docker Compose network, the services always communicate through their internal ports, so the converter reaches the instance creator at `http://oquo-instance-creator:8000` regardless of the published ports.

#### Examples

The examples below use the default ports.

**FOOPS!**

1. Assess an ontology:

   ```bash
   curl -X POST http://localhost:8002/assessOntology \
        -H "Content-Type: application/json;charset=UTF-8" \
        -d '{"ontologyUri": "https://w3id.org/okn/o/sd"}' \
        -o foops_results.json
   ```

   The assessment may take some time, since FOOPS! retrieves the ontology and queries external registries.

2. Convert the results into OQUO-compliant RDF:

   ```bash
   curl -X POST http://localhost:8001/foopsToOquo \
        -H "Content-Type: application/json" \
        -d @foops_results.json \
        -o oquo_results.ttl
   ```

   or, to also get the OQUO module and the values on the scale of the FAIR quality model:

   ```bash
   curl -X POST http://localhost:8001/foopsToOquoModel \
        -H "Content-Type: application/json" \
        -d @foops_results.json \
        -o oquo_model.ttl
   ```

3. Both steps at once:

   ```bash
   curl -s -X POST http://localhost:8002/assessOntology \
        -H "Content-Type: application/json;charset=UTF-8" \
        -d '{"ontologyUri": "https://w3id.org/okn/o/sd"}' \
   | curl -s -X POST http://localhost:8001/foopsToOquoModel \
        -H "Content-Type: application/json" \
        -d @- \
        -o oquo_model.ttl
   ```

**O'FAIRe**

O'FAIRe assesses the ontologies loaded in OntoPortal, identified by their acronym. The ontologies to load are described in `OQUO_EVALUATION/OFAIRE/ontoportal_data/` (e.g. `OQUO-CORE.json` for the OQUO core).

1. Assess an ontology:

   ```bash
   curl -s "http://localhost:9393/ofaire?ontologies=OQUO-CORE&sync" -o ofaire_results.json
   ```

2. Convert the results into OQUO-compliant RDF:

   ```bash
   curl -X POST http://localhost:8001/ofaireToOquo \
        -H "Content-Type: application/json" \
        -d @ofaire_results.json \
        -o oquo_results.ttl
   ```

   or, to also get the OQUO module and the values on the scale of the FAIR quality model, use `/ofaireToOquoModel`. The IRI of the assessed ontology is taken from the results of O'FAIRe; if it is missing, give it in the `ontologyIRI` parameter.

**HURON and OQuaRE**

Their command-line tools generate OQUO-compliant RDF with the results of their metrics on their raw scales. To add the OQUO module of the framework and the values converted to the scale of the OQuaRE quality model, send the results to the instance creator, with the IRI of the module:

```bash
curl -X POST "http://localhost:8000/applyModel" \
     --url-query "ontologyIRI=https://purl.org/oquo-huron" \
     -H "Content-Type: text/turtle" \
     --data-binary @huron_results.ttl \
     -o oquo_model.ttl
```

See [`OQUO_EVALUATION/HURON`](OQUO_EVALUATION/HURON/README.md), [`OQUO_EVALUATION/OQUARE`](OQUO_EVALUATION/OQUARE/README.md) and [`tools`](tools/README.md) for how to run the command-line tools.

**OQuaRE-KG and KGHeartBeat**

Both frameworks write their results to a CSV file, with one row per graph and one column per metric. To convert them into OQUO-compliant RDF, send the CSV to the converter, with the IRI of the evaluated graph:

```bash
curl -X POST "http://localhost:8001/oquarekgToOquoModel" \
     --url-query "graphIRI=https://purl.org/oquo-oquarekg/graphs/monarch-pheno/v1.0.0" \
     -H "Content-Type: text/csv" \
     --data-binary @oquareKG_results.csv \
     -o oquo_model.ttl
```

For KGHeartBeat, use `/kgheartbeatToOquoModel` with the CSV that it generates (`<date>.csv`); only the columns of the metrics of the `oquo-kgheartbeat` module are converted. See [`MONARCH_KG/OQUARE-KG`](MONARCH_KG/OQUARE-KG/README.md) and [`MONARCH_KG/KGHEARTBEAT`](MONARCH_KG/KGHEARTBEAT/README.md) for how to run the frameworks.

**Evaluation scripts**

Each framework folder contains an `evaluate.sh` script that runs the whole pipeline for the ontology or graph it evaluates: it evaluates it, saves the results of the framework in `source_results/` together with the versions used (`environment.txt`), and saves the OQUO-compliant results in `oquo_compliant_results/oquo_model.ttl`.

The instance creator can also be called directly to generate OQUO-compliant RDF from any other source of results; see its [API reference](https://github.com/tecnomod-um/oquo-instance-creator-endpoint#api-reference).

### Running all the use cases

The `evaluate_all.sh` script runs the `evaluate.sh` script of the evaluation of OQUO and of every use case, one after another, validates their results with `shacl_validation.sh` (see [Validation of the results](#validation-of-the-results)), and then compresses the Turtle files generated with `compress_results.sh` (see [Compressed results](#compressed-results)):

```bash
./evaluate_all.sh
```

The evaluation of the OQUO core is run first (OQuaRE, HURON, FOOPS! and O'FAIRe), and then the use cases: D3FEND (OQuaRE and HURON), AgroPortal (O'FAIRe and FOOPS!) and the Monarch knowledge graph (OQuaRE-KG and KGHeartBeat). The AgroPortal and Monarch use cases access the Web; those of Monarch take about an hour each. A failed use case does not stop the others. The output of each use case is shown and also saved in `evaluate_all_logs/`, and a summary with the duration and the result of each use case, of the validation and of the compression is printed at the end. The script exits with code `1` if any use case or validation failed.

To run only some use cases, give their folders:

```bash
./evaluate_all.sh OQUO_EVALUATION/FOOPS D3FEND/HURON
```

The services must be running; set `START_SERVICES=1` to start them first (`docker compose up -d --build --wait`). Set `SKIP_VALIDATION=1` to skip the validation, and `SKIP_COMPRESSION=1` to keep the Turtle files uncompressed.

The AgroPortal use cases assess the ontologies selected in the most recent `AGROPORTAL_FAIR/agroportal_iris_<date>.csv`. The selection is not repeated by default, since it needs an AgroPortal API key and gives a new list; set `RUN_SELECTION=1` to repeat it first (it needs `AGROPORTAL_API_KEY` and the packages of `AGROPORTAL_FAIR/requirements.txt`). Set `SKIP_ASSESSMENT=1` to only convert again the published results of the AgroPortal use cases, without assessing the ontologies.

| Variable | Default | Description |
|---|---|---|
| `START_SERVICES` | `0` | Set to `1` to start the services before the evaluations. |
| `SKIP_VALIDATION` | `0` | Set to `1` not to validate the results with SHACL. |
| `SKIP_COMPRESSION` | `0` | Set to `1` not to compress the Turtle files generated. |
| `RUN_SELECTION` | `0` | Set to `1` to select the AgroPortal ontologies again before their use cases. |
| `SKIP_ASSESSMENT` | `0` | Set to `1` to only convert the results already downloaded in the AgroPortal use cases. |

#### Removing previous results

To make sure that a new run does not mix with the results of a previous one, remove them first with `clean_results.sh`:

```bash
./clean_results.sh -n    # only lists what would be removed
./clean_results.sh       # removes it, after asking for confirmation
./evaluate_all.sh
```

It removes the `source_results/` and `oquo_compliant_results/` folders of every use case (or of the folders given as arguments) and `evaluate_all_logs/`; `-y` skips the confirmation. The selection of the AgroPortal ontologies is kept, since repeating it needs an API key and may give a different list; set `CLEAN_SELECTION=1` to remove it too, and then run `evaluate_all.sh` with `RUN_SELECTION=1`. After cleaning, the AgroPortal use cases cannot be run with `SKIP_ASSESSMENT=1`, since there are no results left to convert.

#### Compressed results

The Turtle files of the results are published compressed with gzip (`*.ttl.gz`). The `evaluate.sh` scripts generate them uncompressed (`*.ttl`), and `evaluate_all.sh` compresses them at the end with `compress_results.sh`, which compresses every `*.ttl` file in the `source_results/` and `oquo_compliant_results/` folders of each use case, replacing the previous `*.ttl.gz` file. After running an `evaluate.sh` script on its own, compress its results in the same way:

```bash
./compress_results.sh D3FEND/HURON
```

The files are compressed with `gzip -n`, which does not record the name or the time of the file, so the same results always give the same compressed file. They can be read with `zcat` (e.g. `zcat OQUO_EVALUATION/HURON/oquo_compliant_results/oquo_model.ttl.gz | head`), or loaded directly with tools that read gzip files, such as rdflib or GraphDB.

### Validation of the results

The `shacl_validation.sh` script validates the OQUO-compliant results with the [SHACL shapes of OQUO](https://github.com/tecnomod-um/oquo/tree/main/SHACL), using [pySHACL](https://github.com/RDFLib/pySHACL), and prints the result of each validation to the console. It does not need the services.

```bash
./shacl_validation.sh
```

By default, it validates the `oquo_model.ttl` file of every use case or, if it is compressed, `oquo_model.ttl.gz`, which is decompressed to a temporary file first. Specific files, compressed or not, can be given as arguments:

```bash
./shacl_validation.sh OQUO_EVALUATION/HURON/oquo_compliant_results/oquo_model.ttl.gz
```

Each `oquo_model.ttl` file is self-contained: it includes the results, the OQUO module of the framework and the ontologies it imports, so it can be validated without loading any other ontology. The script uses the local `pyshacl` command if it is installed, or else runs pySHACL in a Docker container. It exits with code `0` if all the files conform to the shapes, and with code `1` otherwise.

The validation can be configured with the following environment variables:

| Variable | Default | Description |
|---|---|---|
| `SHAPES` | Shapes of OQUO version `v2.2.2` | IRI or path of the SHACL shapes. |
| `INFERENCE` | `none` | Inference applied by pySHACL before validating: `none`, `rdfs`, `owlrl` or `both`. With inference, assets are also validated, but the validation of HURON takes a few minutes. |
| `REPORT` | `0` | Set to `1` to print the full validation report of each file. |
| `PYSHACL_VERSION` | `0.40.2` | Version of pySHACL installed in the container, when `pyshacl` is not installed locally. |
| `PYTHON_IMAGE` | `python:3.12-slim`, fixed by its digest | Docker image used when `pyshacl` is not installed locally. |

For example, to validate the results of FOOPS! with OWL RL inference and print the full report:

```bash
INFERENCE=owlrl REPORT=1 ./shacl_validation.sh OQUO_EVALUATION/FOOPS/oquo_compliant_results/oquo_model.ttl.gz
```

### Inspecting the results in GraphDB

The script `load_graphdb.sh` deploys an instance of GraphDB and loads the turtle file generated for each use case in different named graphs:

- urn:oquo-use-cases:oquo-evaluation: this graph contains the evaluation of OQUO core, including the results of applying the frameworks OQuaRE, HURON, FOOPS! and OFAIRE to the ontology
- urn:oquo-use-cases:d3fend: this graph contains the ontology quality evaluation of D3FENSE ontology, including the results of applying the frameworks OQuaRE and HURON to the ontology
- urn:oquo-use-cases:agroportal: this graph contains the FAIRness evaluation of AgroPortal, including the results of applying the frameworks FOOPS! and OFAIRE to the selected AgroPortal ontologies
- urn:oquo-use-cases:monarch-pheno: this graph contains the knowledge graph quality evaluation of monarch-pheno, including the results of applying the frameworks OQuaRE-KG and KGHeartBeat to the knowledge graph

These graphs can be queried by using SPARQL through the GraphDB instance, whose web interface is available in http://localhost:7200 by default while `load_graphdb.sh` is running. When no graph is specified in the `FROM` clause, GraphDB queries all of them, so that the following query is an example on how to retrieve all the results in a single query:


```
PREFIX eval: <http://purl.org/net/EvaluationResult#>
PREFIX oquo: <https://purl.org/oquo#>
PREFIX prov: <http://www.w3.org/ns/prov#>
PREFIX dcterms: <http://purl.org/dc/terms/>
PREFIX owl: <http://www.w3.org/2002/07/owl#>
PREFIX rdfs: <http://www.w3.org/2000/01/rdf-schema#>
PREFIX xsd: <http://www.w3.org/2001/XMLSchema#>
PREFIX void: <http://rdfs.org/ns/void#>

SELECT ?subject ?characteristic (AVG(?score) AS ?average) (COUNT(?score) AS ?n)
WHERE {
  ?evaluation eval:evaluatedSubject ?subject .
  ?subject a ?type .
  VALUES ?type { owl:Ontology void:Dataset }
  ?qv eval:obtainedFrom ?evaluation ;
      prov:wasDerivedFrom ?raw ;
      eval:hasLiteralValue ?value ;
      eval:forMeasure ?measurement ;
      prov:wasAttributedTo ?agent .
  # Only final values: those from which no other value was derived
  FILTER NOT EXISTS { ?next prov:wasDerivedFrom ?qv }
  OPTIONAL { ?agent dcterms:isVersionOf ?base }
  BIND (COALESCE(?base, ?agent) AS ?framework)
  ?measurement a ?metric .
  ?metric rdfs:subClassOf [ owl:onProperty ?association ;
                            owl:someValuesFrom ?characteristic ] .
  VALUES ?association { oquo:measuresCharacteristicPositively
                        oquo:measuresCharacteristicNegatively }
  # Negative associations invert the value on the five-category OQuaRE scale
  BIND (IF(?association = oquo:measuresCharacteristicNegatively,
           6 - xsd:decimal(?value), xsd:decimal(?value)) AS ?score)
}
GROUP BY ?subject ?characteristic ?framework
ORDER BY ?subject ?characteristic ?framework
```



## Reproducibility

The use cases are designed to be reproducible:

- The original outputs of the frameworks are kept, so that the OQUO-compliant RDF can be regenerated and checked against them.
- The versions of the frameworks are fixed (FOOPS! 0.4.0, O'FAIRe at a given commit, HURON 0.0.16, OQuaRE 0.0.13, OQuaRE-KG 0.1.1 and KGHeartBeat 2.0), all the services and frameworks are run in Docker containers, the versions of the Python packages of OQuaRE-KG and KGHeartBeat are pinned in their `requirements.txt` files, and the versions used in each run are recorded in the `source_results/environment.txt` file of each framework folder.
- All the Docker images are fixed by their digest (`image:tag@sha256:…`): the images of the services, those of OntoPortal (whose tags, such as `master`, change over time), the base images of the images built locally, and those run by the `evaluate.sh` scripts. A new run uses exactly the same images, and the `environment.txt` and `conversion.txt` files record the digest of each image used.
- The evaluated ontologies and graph are identified by their version IRIs (e.g. `https://purl.org/oquo-core/v2.2.2`, `http://d3fend.mitre.org/ontologies/d3fend/1.6.0/d3fend.owl` and `https://purl.org/oquo-oquarekg/graphs/monarch-pheno/v1.0.0`), and the checksum of the content evaluated is recorded with the versions.
- The configuration of the frameworks is kept with the results: for instance, the annotation properties that HURON considers names, synonyms and descriptions are given in a file (`huron_properties.json`) and recorded by HURON in its results.
- OQUO modules are imported through their PURLs, so that they can be moved to other repositories without affecting the ontologies that import them.
- All the use cases can be run with a single command (`evaluate_all.sh`, see [Running all the use cases](#running-all-the-use-cases)).
- The OQUO-compliant results can be validated with the [SHACL shapes of OQUO](https://github.com/tecnomod-um/oquo/tree/main/SHACL) by running `shacl_validation.sh` (see [Validation of the results](#validation-of-the-results)).

The AgroPortal use cases depend on the state of AgroPortal and of the servers of its ontologies at the time of the run, which cannot be repeated: the selection, the O'FAIRe assessments computed by AgroPortal and the FOOPS! assessments are kept, with the time of each download or assessment, the version IRI assessed and the checksum of the content of each version IRI, and their conversion into OQUO-compliant RDF can be repeated with `SKIP_ASSESSMENT=1`.

Some metrics depend on external services or on the Web, such as the resolution of the IRI of an ontology, its presence in metadata registries, the dereferenceability of the URIs of a graph or the Linked Open Vocabularies service used by KGHeartBeat, so a new evaluation may give different results from the ones in this repository if those services change. See the README of each framework folder for the details.

## Related resources

| Resource | Description |
|---|---|
| [oquo](https://github.com/tecnomod-um/oquo) | OQUO core and quality models of ontologies (e.g. OQuaRE, FAIR). |
| [oquo-instance-creator-endpoint](https://github.com/tecnomod-um/oquo-instance-creator-endpoint) | REST service that turns evaluation results into OQUO-compliant RDF. |
| [oquo-instance-creator](https://github.com/tecnomod-um/oquo-instance-creator) | Java library behind the REST service. |
| [HURON](https://github.com/tecnomod-um/huron) | Framework for assessing the human readability of ontologies, with its own OQUO module. |
| [OQuaRE](https://github.com/tecnomod-um/oquare) | Framework for evaluating the quality of ontologies based on SQuaRE, with its own OQUO module. |
| [OQuaRE-KG](https://github.com/tecnomod-um/oquare-kg) | Framework for evaluating the quality of knowledge graphs based on OQuaRE, with the OQuaRE-KG quality model and its own OQUO module. |
| [FOOPS!](https://github.com/oeg-upm/fair_ontologies) | Ontology pitfall scanner for the FAIR principles. |
| [O'FAIRe](https://github.com/agroportal/fairness) | Ontology FAIRness evaluator of the OntoPortal repositories. |
| [KGHeartBeat](https://github.com/isislab-unisa/KGHeartbeat) | Tool for evaluating the quality of knowledge graphs through their SPARQL endpoints. |
| [ontoportal_docker](https://github.com/ontoportal-lirmm/ontoportal_docker) | Docker appliance of OntoPortal, on which the OntoPortal service is based. |
| [QASAR](https://semantics.inf.um.es/qasar) | Ontology quality assurance platform whose data model is OQUO. |

## Status

This repository is under active development. Quality models, frameworks and use cases will be added progressively.

## How to cite

If you use OQUO, please cite:

> Abad-Navarro, F., Duque-Ramos, A., Quesada-Martínez, M., Juanes-Cortés, B. and Fernández-Breis, J. T. (2026). OQUO: Towards a Unified Semantic Model of Ontology Quality. In *Proceedings of the 18th International Joint Conference on Knowledge Discovery, Knowledge Engineering and Knowledge Management (IC3K 2026) - Volume 2: KEOD*, pages 1037-1044. SciTePress. https://doi.org/10.5220/0015451300004985

## License

See the [LICENSE](LICENSE) file. FOOPS!, O'FAIRe, OntoPortal and KGHeartBeat are distributed under their own licenses; see their repositories. The copy of KGHeartBeat in `tools/kgheartbeat/KGHeartBeat-2.0/` keeps its MIT license.

## Contact

[TECNOMOD research group](https://github.com/tecnomod-um), Universidad de Murcia.