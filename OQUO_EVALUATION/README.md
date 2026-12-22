# Evaluation of the OQUO core

Evaluation of the quality of the OQUO core (version 2.2.2, `https://purl.org/oquo-core/v2.2.2`) with four ontology quality frameworks, whose results are represented as OQUO-compliant RDF. OQUO is thus evaluated with the same modules and pipelines that it provides for other ontologies.

| Folder | Framework | Quality model | OQUO module |
|---|---|---|---|
| [`OQUARE/`](OQUARE/) | [OQuaRE](https://github.com/tecnomod-um/oquare) metrics 0.0.13 | OQuaRE | [`oquo-oquare`](https://purl.org/oquo-oquare) (`https://purl.org/oquo-oquare`) |
| [`HURON/`](HURON/) | [HURON](https://github.com/tecnomod-um/huron) 0.0.16 | OQuaRE | [`oquo-huron`](https://purl.org/oquo-huron) (`https://purl.org/oquo-huron`) |
| [`FOOPS/`](FOOPS/) | [FOOPS!](https://w3id.org/foops/) 0.4.0 | FAIR | [`oquo-foops`](../modules/oquo-foops.owl) (`https://purl.org/oquo-foops`) |
| [`OFAIRE/`](OFAIRE/) | [O'FAIRe](https://github.com/agroportal/fairness) (commit `24def6b`) | FAIR | [`oquo-ofaire`](../modules/oquo-ofaire.owl) (`https://purl.org/oquo-ofaire`) |

The same frameworks are applied to other resources in the use cases: OQuaRE and HURON to the [D3FEND ontology](../D3FEND/), and FOOPS! and O'FAIRe to the [ontologies of AgroPortal](../AGROPORTAL_FAIR/).

## The OQuaRE quality model

The OQuaRE quality model ([`oquo-oquare-qm`](https://purl.org/oquo-oquare-qm), `https://purl.org/oquo-oquare-qm`) represents in OQUO the quality model of [OQuaRE](https://doi.org/10.3316/informit.265844843145749), a framework for evaluating the quality of ontologies adapted from the SQuaRE (ISO/IEC 25000) standard for software quality:

- The quality characteristics of OQuaRE (e.g. structural, functional adequacy, maintainability) and their subcharacteristics are quality characteristics of OQUO.
- Characteristics and subcharacteristics are measured on an ordinal scale of five categories (`oquo-oquare-qm:OquareFiveCategoriesScale`), from 1 (worst) to 5 (best).

Two frameworks are used with this model, which measure different aspects of an ontology:

- **OQuaRE** measures the structure of an ontology with metrics adapted from software engineering, such as the depth of its subsumption hierarchy, the lack of cohesion in methods, tangledness or relationship richness.
- **HURON** assesses the human readability of an ontology: its metrics measure the names, descriptions and synonyms of its classes and properties, and the lexical regularities and systematic naming of its labels.

## The FAIR quality model

The FAIR quality model ([`oquo-fair-qm`](https://purl.org/oquo-fair-qm), `https://purl.org/oquo-fair-qm`) represents the [FAIR Guiding Principles](https://doi.org/10.1038/sdata.2016.18) as a quality model of OQUO:

- The four FAIR principles (Findable, Accessible, Interoperable and Reusable) are quality characteristics, and their sub-principles (F1–F4, A1, A1.1, A1.2, A2, I1–I3, R1, R1.1–R1.3) are their subcharacteristics.
- Characteristics and subcharacteristics are measured on a percentage scale of degree of compliance (`oquo-fair-qm:PercentageScale`, from 0 to 100).

Two frameworks are used with this model, which assess the FAIRness of ontologies in different ways:

- **FOOPS!** runs a set of checks on the ontology and its metadata, each one associated with a FAIR principle, and reports the proportion of tests passed by each check.
- **O'FAIRe** answers a set of questions about the metadata of an ontology stored in an OntoPortal repository, each one associated with a FAIR principle, and gives a number of credits to each answer.

Both quality models are maintained in the [oquo](https://github.com/tecnomod-um/oquo) repository, together with the OQUO core, and are imported by the modules of the frameworks through their persistent URLs.

## Framework modules and pipelines

Each module defines the metrics of its framework, associates them with the characteristics of the quality model they measure, and defines conversions from their raw scales into the scale of the model. This makes the results of the frameworks that share a quality model comparable, characteristic by characteristic.

**OQuaRE and HURON** provide their own OQUO modules, maintained in their own repositories, and their command-line tools (in [`tools`](../tools/)) generate OQUO-compliant RDF themselves, through [oquo-instance-creator](https://github.com/tecnomod-um/oquo-instance-creator). They give only the results of their metrics, on their raw scales; the module, with the ontologies it imports, and the converted values are added by the `/applyModel` method of the `oquo-instance-creator` service:

```
 ontology ──▶ command-line tool ──OQUO RDF (raw values)──▶ oquo-instance-creator (/applyModel)
              (OQuaRE, HURON)                                       │
                                                                    └──▶ OQUO-compliant RDF with the module
                                                                         and the converted values (Turtle)
```

**FOOPS! and O'FAIRe** do not generate OQUO-compliant RDF. Their modules were defined for this repository and are in the [`modules`](../modules/) folder, and their results are converted by the [`to-oquo-converter`](../services/to-oquo-converter/) service, which uses `oquo-instance-creator` to add the module and the converted values:

```
 ontology ──▶ framework ──results (JSON)──▶ to-oquo-converter ──▶ oquo-instance-creator
              (FOOPS!,                      (/foopsToOquoModel,           │
               O'FAIRe)                      /ofaireToOquoModel)          └──▶ OQUO-compliant RDF with the module
                                                                               and the converted values (Turtle)
```

## Contents

Each framework folder contains:

| File or folder | Content |
|---|---|
| `README.md` | Description of the evaluation and how to reproduce it. |
| `evaluate.sh` | Script that evaluates the OQUO core with the framework and represents the results as OQUO-compliant RDF. |
| `source_results/` | Results of the framework, as generated by it (Turtle for OQuaRE and HURON, JSON for FOOPS! and O'FAIRe), and the versions used to obtain them (`environment.txt`). |
| `oquo_compliant_results/` | The results as OQUO-compliant RDF, with the OQUO module of the framework and the converted values (`oquo_model.ttl.gz`). |

`HURON/` also contains `huron_properties.json`, with the annotation properties that HURON considers names, synonyms and descriptions, and `OFAIRE/` contains `ontoportal_data/`, with the description of the OQUO core loaded in OntoPortal to be assessed by O'FAIRe.

## Running the evaluations

The services that evaluate the ontologies and convert the results are in the [`services`](../services/) folder; see the [main README](../README.md#running-the-services) for how to start them. OQuaRE and HURON need only `oquo-instance-creator`, and are run locally with Java or, if it is not installed, in a Docker container. Then run the `evaluate.sh` script of each framework folder; see the README of each folder for the details and for the options of the scripts. All the evaluations are also run by [`evaluate_all.sh`](../README.md#running-all-the-use-cases).
