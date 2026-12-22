"""Conversion of the results of KGHeartBeat (https://github.com/isislab-unisa/KGHeartbeat) to OQUO, with the
module oquo-kgheartbeat.

KGHeartBeat writes its results to a CSV file (<date>.csv, in "Analysis results") with one row per evaluated
graph and one column per measure. Only the columns of the metrics defined in oquo-kgheartbeat are converted;
the rest (descriptive statistics, performance of the SPARQL endpoint, metadata, aggregated scores) are ignored.
KGHeartBeat identifies each graph by its SPARQL endpoint, so the IRI of the evaluated graph must be given in the
parameter graphIRI.

Values that KGHeartBeat could not compute ("-", "insufficient data", "Unable to retrieve ... from the endpoint")
are not converted. Some values are written with a decimal comma (e.g. "0,25") or with a note after the number
(e.g. "0.98 (out of 58457 triples considered)"); only the number is taken.
"""
import csv
import io
import re
from datetime import datetime, timezone

from fastapi import APIRouter, HTTPException, Query, Request, Response

from oquo_client import create_oquo_rdf

router = APIRouter()

OQUO_KGHEARTBEAT_NS = "https://purl.org/oquo-kgheartbeat#"
KGHEARTBEAT_AGENT_IRI = OQUO_KGHEARTBEAT_NS + "kgheartbeat-software-agent"
# Version IRI of the module, so that the results do not change if a new version of the
# module is published (the unversioned IRI resolves to the latest version)
OQUO_KGHEARTBEAT_IRI = 'https://purl.org/oquo-kgheartbeat/v1.0.0'
# Version of KGHeartBeat whose results are converted (the one evaluated in the use case)
KGHEARTBEAT_VERSION = '2.0'
HIGHER_BEST = 'http://purl.org/net/QualityModel#HigherBest'
LOWER_BEST = 'http://purl.org/net/QualityModel#LowerBest'
DATASET_TYPE_IRI = 'http://rdfs.org/ns/void#Dataset'
RATIO = 'ratio'
BOOLEAN = 'boolean'

# Column of the CSV of KGHeartBeat -> (local name of the metric in oquo-kgheartbeat, ranking function of its
# raw scale, type of value), as defined in the module
KGHEARTBEAT_METRICS = {
    "Triples with empty annotation problem": ("KGHTriplesWithEmptyAnnotationMetric", HIGHER_BEST, RATIO),
    "Triples with white space in annotation(at the beginning or at the end)":
        ("KGHTriplesWithWhiteSpaceInAnnotationMetric", HIGHER_BEST, RATIO),
    "Triples with malformed data type literals problem": ("KGHMalformedDatatypeLiteralsMetric", HIGHER_BEST, RATIO),
    "Functional properties with inconsistent values":
        ("KGHFunctionalPropertiesWithInconsistentValuesMetric", HIGHER_BEST, RATIO),
    "Invalid usage of inverse-functional properties":
        ("KGHInvalidUsageOfInverseFunctionalPropertiesMetric", HIGHER_BEST, RATIO),
    "CS2-value": ("KGHMisplacedClassesOrPropertiesMetric", HIGHER_BEST, RATIO),
    "Undefined class used without declaration": ("KGHUndefinedClassesMetric", HIGHER_BEST, RATIO),
    "Undefined properties used without declaration": ("KGHUndefinedPropertiesMetric", HIGHER_BEST, RATIO),
    "Deprecated classes/properties used": ("KGHDeprecatedClassesOrPropertiesMetric", HIGHER_BEST, RATIO),
    "Entities as member of disjoint class": ("KGHEntitiesAsMembersOfDisjointClassesMetric", LOWER_BEST, RATIO),
    "Extensional conciseness": ("KGHExtensionalConcisenessMetric", HIGHER_BEST, RATIO),
    "Intensional conciseness": ("KGHIntensionalConcisenessMetric", HIGHER_BEST, RATIO),
    "IN4-value": ("KGHBlankNodesMetric", HIGHER_BEST, RATIO),
    "RC2-value": ("KGHProlixRDFFeaturesMetric", HIGHER_BEST, RATIO),
    "U1-value": ("KGHLabelCoverageMetric", HIGHER_BEST, RATIO),
    "URIs Deferenceability": ("KGHURIDereferenceabilityMetric", HIGHER_BEST, RATIO),
    "Interlinking completeness": ("KGHInterlinkingCompletenessMetric", HIGHER_BEST, RATIO),
    "Ontology Hijacking problem": ("KGHOntologyHijackingMetric", LOWER_BEST, BOOLEAN),
}

# A number at the beginning of the value, with a decimal point or comma, optionally followed by a note
NUMBER = re.compile(r"^(-?\d+(?:[.,]\d+)?(?:[eE][-+]?\d+)?)(?:\s+\(.*\))?$")


def parse_value(column, raw_value):
    """Value of a metric, as expected by its raw scale in oquo-kgheartbeat, or None if KGHeartBeat could not
    compute it:
    - boolean metrics (nominal scales): "true" or "false", the labels of the categories of the scale;
    - the rest: a number between 0 and 1."""
    value = raw_value.strip()
    value_type = KGHEARTBEAT_METRICS[column][2]
    if value_type == BOOLEAN:
        if value in ("True", "False"):
            return value.lower()
        return None
    match = NUMBER.match(value)
    if not match:
        return None
    number = float(match.group(1).replace(",", "."))
    if not 0.0 <= number <= 1.0:
        raise HTTPException(status_code=400, detail=f"Value out of [0, 1] for {column}: {value}")
    return number


def generate_oquo_observation(graph_iri, column, value, timestamp):
    metric_name, ranking_function, _ = KGHEARTBEAT_METRICS[column]
    oquo_metric_iri = OQUO_KGHEARTBEAT_NS + metric_name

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
    oquo_observation['agentIRI'] = KGHEARTBEAT_AGENT_IRI
    oquo_observation['agentTypeIRI'] = 'http://www.w3.org/ns/prov#SoftwareAgent'
    oquo_observation['agentVersion'] = KGHEARTBEAT_VERSION
    return oquo_observation


def execute_convert_kgheartbeat_to_oquo(kgheartbeat_csv: str, graph_iri: str, model_iri: str = None):
    reader = csv.reader(io.StringIO(kgheartbeat_csv))
    try:
        header = [column.strip() for column in next(reader)]
    except StopIteration:
        raise HTTPException(status_code=400, detail="The KGHeartBeat results are empty")
    rows = [row for row in reader if any(cell.strip() for cell in row)]
    if not rows:
        raise HTTPException(status_code=400, detail="The KGHeartBeat results contain no graphs")
    if len(rows) > 1:
        raise HTTPException(status_code=400,
                            detail=f"The KGHeartBeat results contain {len(rows)} graphs, but only one graph IRI "
                                   "can be given; convert the results of each graph separately")
    missing = [column for column in KGHEARTBEAT_METRICS if column not in header]
    if missing:
        raise HTTPException(status_code=400,
                            detail=f"Columns of KGHeartBeat not found (is it KGHeartBeat 2.0?): {', '.join(missing)}")
    row = dict(zip(header, rows[0]))

    timestamp = datetime.now(timezone.utc).isoformat(timespec="seconds")
    oquo_observations = []
    for column in KGHEARTBEAT_METRICS:
        value = parse_value(column, row[column])
        if value is not None:
            oquo_observations.append(generate_oquo_observation(graph_iri, column, value, timestamp))
    return create_oquo_rdf(oquo_observations, model_iri)


CSV_BODY = {"requestBody": {"required": True,
                              "description": "The CSV file generated by KGHeartBeat (<date>.csv, in \"Analysis results\")",
                              "content": {"text/csv": {"schema": {"type": "string"}}}}}
GRAPH_IRI_DESCRIPTION = ("IRI of the evaluated graph. Preferably its version IRI, so that different versions can be "
                         "told apart.")


async def read_csv(request: Request) -> str:
    return (await request.body()).decode("utf-8-sig")


@router.post("/kgheartbeatToOquo", openapi_extra=CSV_BODY)
async def convert_kgheartbeat_to_oquo(request: Request,
                                      graphIRI: str = Query(..., description=GRAPH_IRI_DESCRIPTION)):
    turtle = execute_convert_kgheartbeat_to_oquo(await read_csv(request), graphIRI)
    return Response(content=turtle, media_type="text/turtle")


@router.post("/kgheartbeatToOquoModel", openapi_extra=CSV_BODY)
async def convert_kgheartbeat_to_oquo_model(request: Request,
                                            graphIRI: str = Query(..., description=GRAPH_IRI_DESCRIPTION),
                                            modelIRI: str = Query(OQUO_KGHEARTBEAT_IRI,
                                                                  description="IRI of the OQUO module that describes "
                                                                              "the KGHeartBeat metrics. By default, "
                                                                              "oquo-kgheartbeat.")):
    turtle = execute_convert_kgheartbeat_to_oquo(await read_csv(request), graphIRI, modelIRI)
    return Response(content=turtle, media_type="text/turtle")
