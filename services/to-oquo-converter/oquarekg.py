"""Conversion of the results of OQuaRE-KG (https://github.com/tecnomod-um/oquare-kg) to OQUO, with the module oquo-oquarekg.

OQuaRE-KG writes its results to a CSV file (oquareKG_results.csv) with one row per evaluated graph and one
column per metric, named after the metric (e.g. "Annotation richness metric"). The CSV identifies each graph
only by the name of its file, so the IRI of the evaluated graph must be given in the parameter graphIRI.
"""
import ast
import csv
import io
from datetime import datetime, timezone

from fastapi import APIRouter, HTTPException, Query, Request, Response

from oquo_client import create_oquo_rdf

router = APIRouter()

OQUO_OQUAREKG_NS = "https://purl.org/oquo-oquarekg#"
OQUAREKG_AGENT_IRI = OQUO_OQUAREKG_NS + "oquarekg-software-agent"
# Version IRI of the module, so that the results do not change if a new version of the
# module is published (the unversioned IRI resolves to the latest version)
OQUO_OQUAREKG_IRI = 'https://purl.org/oquo-oquarekg/v1.0.0'
# Version of OQuaRE-KG whose results are converted (the one pinned in the requirements of the use case)
OQUAREKG_VERSION = '0.1.1'
HIGHER_BEST = 'http://purl.org/net/QualityModel#HigherBest'
LOWER_BEST = 'http://purl.org/net/QualityModel#LowerBest'
DATASET_TYPE_IRI = 'http://rdfs.org/ns/void#Dataset'

# Column of the CSV of OQuaRE-KG -> (local name of the metric in oquo-oquarekg, ranking function of its raw
# scale, as defined in the module)
OQUAREKG_METRICS = {
    "Annotation richness metric": ("KGAnnotationRichnessMetric", HIGHER_BEST),
    "Basic provenance metric": ("KGProvisionOfBasicProvenanceInformationMetric", HIGHER_BEST),
    "Classes per instance metric": ("KGClassesPerInstanceMetric", HIGHER_BEST),
    "Compatible datatype metric": ("KGCompatibleDatatypeMetric", HIGHER_BEST),
    "Deprecated terms metric": ("KGUsageOfDeprecatedClassesOrPropertiesMetric", LOWER_BEST),
    "Dereferenceable uris metric": ("KGDereferenceabilityOfTheURIMetric", HIGHER_BEST),
    "Descriptions per instance metric": ("KGDescriptionsPerInstanceMetric", HIGHER_BEST),
    "Different serialisation formats metric": ("KGDifferentSerialisationFormatsMetric", HIGHER_BEST),
    "Entities with no type metric": ("KGEntitiesWithNoTypeMetric", LOWER_BEST),
    "Evidence metric": ("KGEvidenceMetric", HIGHER_BEST),
    "Extensional conciseness metric": ("KGExtensionalConcisenessMetric", HIGHER_BEST),
    "Human readable license metric": ("KGHumanReadableLicenseMetric", HIGHER_BEST),
    "Instances with multiple types metric": ("KGInstancesWithMultipleTypesMetric", LOWER_BEST),
    "Instances with no description metric": ("KGInstancesWithNoDescriptionMetric", LOWER_BEST),
    "Instances with no name metric": ("KGInstancesWithNoNameMetric", LOWER_BEST),
    "Instances with no synonyms metric": ("KGInstancesWithNoSynonymMetric", LOWER_BEST),
    "Machine license metric": ("KGMachineReadableLicenseMetric", HIGHER_BEST),
    "Misplaced class property metric": ("KGMisplacedClassesOrPropertiesMetric", LOWER_BEST),
    "Misused properties metric": ("KGMisusedOWLDatatypeOrObjectPropertiesMetric", LOWER_BEST),
    "Multiple languages metric": ("KGUsageOfMultipleLanguagesMetric", HIGHER_BEST),
    "Names per instance metric": ("KGNamesPerInstanceMetric", HIGHER_BEST),
    "Relations per node metric": ("KGRelationsPerNodeMetric", HIGHER_BEST),
    "Reuse terms metric": ("KGReuseOfExistingTermsMetric", HIGHER_BEST),
    "Synonyms per instance metric": ("KGSynonymsPerInstanceMetric", HIGHER_BEST),
    "Traceability of the data metric": ("KGTraceabilityOfTheDataMetric", HIGHER_BEST),
    "Usage of undefined terms metric": ("KGUsageOfUndefinedClassesAndPropertiesMetric", LOWER_BEST),
    "Used vocabularies metric": ("KGIndicationOfUsedVocabulariesMetric", HIGHER_BEST),
    "Valid format metric": ("KGValidFormatMetric", HIGHER_BEST),
}


def parse_value(column, raw_value):
    """Value of a metric, as expected by its raw scale in oquo-oquarekg:
    - boolean metrics (nominal scales): "true" or "false", the labels of the categories of the scale;
    - different serialisation formats: OQuaRE-KG reports the set of formats found, so its size is given;
    - the rest: a number."""
    value = raw_value.strip()
    if value == "":
        return None
    if value in ("True", "False"):
        return value.lower()
    if column == "Different serialisation formats metric":
        formats = set() if value == "set()" else ast.literal_eval(value)
        return len(formats)
    try:
        return float(value)
    except ValueError:
        raise HTTPException(status_code=400, detail=f"Unexpected value for {column}: {value}")


def generate_oquo_observation(graph_iri, column, value, timestamp):
    metric_name, ranking_function = OQUAREKG_METRICS[column]
    oquo_metric_iri = OQUO_OQUAREKG_NS + metric_name

    oquo_observation = {}
    oquo_observation['sourceDocumentIRI'] = graph_iri
    oquo_observation['sourceDocumentTypeIRI'] = DATASET_TYPE_IRI
    oquo_observation['featureOfInterestIRI'] = graph_iri
    oquo_observation['featureOfInterestTypeIRI'] = DATASET_TYPE_IRI
    oquo_observation['metricUsedIRI'] = oquo_metric_iri
    oquo_observation['scaleIRI'] = oquo_metric_iri + 'Scale'
    oquo_observation['scaleTypeIRI'] = 'https://purl.org/oquo#RawScale'
    oquo_observation['rankingFunctionIRI'] = ranking_function
    oquo_observation['value'] = value
    oquo_observation['timestamp'] = timestamp
    oquo_observation['agentIRI'] = OQUAREKG_AGENT_IRI
    oquo_observation['agentTypeIRI'] = 'http://www.w3.org/ns/prov#SoftwareAgent'
    oquo_observation['agentVersion'] = OQUAREKG_VERSION
    return oquo_observation


def execute_convert_oquarekg_to_oquo(oquarekg_csv: str, graph_iri: str, model_iri: str = None):
    rows = list(csv.DictReader(io.StringIO(oquarekg_csv)))
    if not rows:
        raise HTTPException(status_code=400, detail="The OQuaRE-KG results contain no graphs")
    if len(rows) > 1:
        raise HTTPException(status_code=400,
                            detail=f"The OQuaRE-KG results contain {len(rows)} graphs, but only one graph IRI "
                                   "can be given; convert the results of each graph separately")
    row = rows[0]

    unknown = [column for column in row if column != "graph" and column not in OQUAREKG_METRICS]
    if unknown:
        raise HTTPException(status_code=400, detail=f"Unknown OQuaRE-KG metrics: {', '.join(unknown)}")

    timestamp = datetime.now(timezone.utc).isoformat(timespec="seconds")
    oquo_observations = []
    for column in OQUAREKG_METRICS:
        if column not in row:
            continue
        value = parse_value(column, row[column])
        if value is not None:
            oquo_observations.append(generate_oquo_observation(graph_iri, column, value, timestamp))
    return create_oquo_rdf(oquo_observations, model_iri)


CSV_BODY = {"requestBody": {"required": True, "description": "oquareKG_results.csv, as generated by OQuaRE-KG",
                              "content": {"text/csv": {"schema": {"type": "string"}}}}}
GRAPH_IRI_DESCRIPTION = ("IRI of the evaluated graph. Preferably its version IRI, so that different versions can be "
                         "told apart.")


async def read_csv(request: Request) -> str:
    return (await request.body()).decode("utf-8-sig")


@router.post("/oquarekgToOquo", openapi_extra=CSV_BODY)
async def convert_oquarekg_to_oquo(request: Request,
                                   graphIRI: str = Query(..., description=GRAPH_IRI_DESCRIPTION)):
    turtle = execute_convert_oquarekg_to_oquo(await read_csv(request), graphIRI)
    return Response(content=turtle, media_type="text/turtle")


@router.post("/oquarekgToOquoModel", openapi_extra=CSV_BODY)
async def convert_oquarekg_to_oquo_model(request: Request,
                                         graphIRI: str = Query(..., description=GRAPH_IRI_DESCRIPTION),
                                         modelIRI: str = Query(OQUO_OQUAREKG_IRI,
                                                               description="IRI of the OQUO module that describes "
                                                                           "the OQuaRE-KG metrics. By default, "
                                                                           "oquo-oquarekg.")):
    turtle = execute_convert_oquarekg_to_oquo(await read_csv(request), graphIRI, modelIRI)
    return Response(content=turtle, media_type="text/turtle")
