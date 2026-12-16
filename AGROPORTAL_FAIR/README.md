# FAIRness of the AgroPortal ontologies

Use case of OQUO based on the [FAIR quality model](../FAIR/README.md#the-fair-quality-model), in which the ontologies of the [AgroPortal](https://agroportal.eu/) repository are assessed with FAIR assessment tools and their results are represented as OQUO-compliant RDF.

The [`FAIR`](../FAIR/) use cases assess a single ontology, the OQUO core, with tools run locally. This use case applies the same modules to the ontologies of a repository in production: AgroPortal assesses its ontologies with its own deployment of O'FAIRe, and an external tool, FOOPS!, assesses the same versions. Represented with OQUO, the results of both tools can be queried and combined in the same way for all the ontologies.

Each ontology is identified by its version IRI, so that both tools refer to the same version, and only the ontologies whose version IRI returns an OWL ontology are included.

## Use cases

| Folder | Framework | OQUO module | Evaluated ontologies |
|---|---|---|---|
| [`OFAIRE/`](OFAIRE/) | [O'FAIRe](https://github.com/agroportal/fairness), as deployed in AgroPortal | [`oquo-ofaire`](../FAIR/OFAIRE/oquo_module/oquo-ofaire.owl) (`https://purl.org/oquo-ofaire`) | The ontologies of AgroPortal with a resolvable version IRI |
| `FOOPS/` (in preparation) | [FOOPS!](https://w3id.org/foops/) 0.4.0 | [`oquo-foops`](../FAIR/FOOPS/oquo_module/oquo-foops.owl) (`https://purl.org/oquo-foops`) | The same version IRIs |

The modules are those of the [`FAIR`](../FAIR/) use cases, so this folder does not include them.