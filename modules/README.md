# OQUO modules defined in this repository

OQUO modules of the frameworks that do not provide their own. Each module defines the metrics of its framework, their raw scales, the conversions of these scales into the scale of a quality model, the issue types the framework reports (if any) and the software agent to which the results are attributed.

| File | Module | Framework | Quality model | Used in |
|---|---|---|---|---|
| [`oquo-foops.owl`](oquo-foops.owl) | `https://purl.org/oquo-foops` (v1.0.0) | [FOOPS!](https://w3id.org/foops/) 0.4.0 | FAIR (`oquo-fair-qm`) | [`OQUO_EVALUATION/FOOPS`](../OQUO_EVALUATION/FOOPS/), [`AGROPORTAL_FAIR/FOOPS`](../AGROPORTAL_FAIR/FOOPS/) |
| [`oquo-ofaire.owl`](oquo-ofaire.owl) | `https://purl.org/oquo-ofaire` (v1.0.0) | [O'FAIRe](https://github.com/agroportal/fairness) | FAIR (`oquo-fair-qm`) | [`OQUO_EVALUATION/OFAIRE`](../OQUO_EVALUATION/OFAIRE/), [`AGROPORTAL_FAIR/OFAIRE`](../AGROPORTAL_FAIR/OFAIRE/) |
| [`oquo-kgheartbeat.owl`](oquo-kgheartbeat.owl) | `https://purl.org/oquo-kgheartbeat` (v1.0.0) | [KGHeartBeat](https://github.com/isislab-unisa/KGHeartbeat) 2.0 | OQuaRE-KG (`oquo-oquarekg-qm`) | [`MONARCH_KG/KGHEARTBEAT`](../MONARCH_KG/KGHEARTBEAT/) |

The modules are not endorsed by the authors of the frameworks. They are applied to the results of the frameworks by the [`to-oquo-converter`](../services/to-oquo-converter/) service, which loads them through their persistent URLs.

The modules of OQuaRE ([`oquo-oquare`](https://purl.org/oquo-oquare)), HURON ([`oquo-huron`](https://purl.org/oquo-huron)) and OQuaRE-KG ([`oquo-oquarekg`](https://purl.org/oquo-oquarekg)) are maintained in the repositories of these frameworks, and are not copied here.
