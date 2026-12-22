"""Conversion of the results of FOOPS! (https://w3id.org/foops/) to OQUO, with the module oquo-foops.

- POST /foopsToOquo, /foopsToOquoModel: the results of one FOOPS! assessment.
- POST /foopsBatchToOquoModel: several FOOPS! results, each with the IRI of the assessed
  ontology and the time of the assessment, in a single OQUO-compliant RDF with the module.
"""
from datetime import datetime, timezone
from typing import List, Optional

from fastapi import APIRouter, Body, HTTPException, Query, Response
from pydantic import BaseModel

from oquo_client import create_oquo_rdf

router = APIRouter()
# Version IRI of the module, so that the results do not change if a new version of the
# module is published (the unversioned IRI resolves to the latest version)
OQUO_FOOPS_IRI = 'https://purl.org/oquo-foops/v1.0.0'
# Version of FOOPS! run by the foops service
DEFAULT_AGENT_VERSION = '0.4.0'
ONTOLOGY_IRI_DESCRIPTION = ("IRI of the assessed ontology, e.g. its version IRI. By default, the one reported "
                            "by FOOPS! (ontology_URI).")
TIMESTAMP_DESCRIPTION = "Time of the assessment (ISO 8601). By default, the time of the conversion."
AGENT_VERSION_DESCRIPTION = "Version of FOOPS! that produced the results. By default, 0.4.0, the version of the service."
FOOPS_TEST_TO_OQUO_METRIC = {
    "https://w3id.org/foops/test/CN1":        "https://purl.org/oquo-foops#ContentNegotiationMetric",
    "https://w3id.org/foops/test/DOC1":       "https://purl.org/oquo-foops#HTMLDocumentationMetric",
    "https://w3id.org/foops/test/FIND1":      "https://purl.org/oquo-foops#OntologyPrefixDeclaredMetric",
    "https://w3id.org/foops/test/FIND2":      "https://purl.org/oquo-foops#PrefixInCommunityRegistryMetric",
    "https://w3id.org/foops/test/FIND3":      "https://purl.org/oquo-foops#OntologyInMetadataRegistryMetric",
    "https://w3id.org/foops/test/FIND_3_BIS": "https://purl.org/oquo-foops#MetadataAccessibleWithoutOntologyMetric",
    "https://w3id.org/foops/test/HTTP1":      "https://purl.org/oquo-foops#OpenProtocolMetric",
    "https://w3id.org/foops/test/OM1":        "https://purl.org/oquo-foops#MinimumMetadataMetric",
    "https://w3id.org/foops/test/OM2":        "https://purl.org/oquo-foops#RecommendedMetadataMetric",
    "https://w3id.org/foops/test/OM3":        "https://purl.org/oquo-foops#DetailedMetadataMetric",
    "https://w3id.org/foops/test/OM4.1":      "https://purl.org/oquo-foops#LicenseAvailableMetric",
    "https://w3id.org/foops/test/OM4.2":      "https://purl.org/oquo-foops#LicenseResolvableMetric",
    "https://w3id.org/foops/test/OM5.1":      "https://purl.org/oquo-foops#BasicProvenanceMetadataMetric",
    "https://w3id.org/foops/test/OM5.2":      "https://purl.org/oquo-foops#DetailedProvenanceMetadataMetric",
    "https://w3id.org/foops/test/PURL1":      "https://purl.org/oquo-foops#PersistentURLMetric",
    "https://w3id.org/foops/test/RDF1":       "https://purl.org/oquo-foops#RDFAvailabilityMetric",
    "https://w3id.org/foops/test/URI1":       "https://purl.org/oquo-foops#OntologyURIResolvableMetric",
    "https://w3id.org/foops/test/URI2":       "https://purl.org/oquo-foops#ConsistentOntologyIDMetric",
    "https://w3id.org/foops/test/VER1":       "https://purl.org/oquo-foops#VersionIRIDeclaredMetric",
    "https://w3id.org/foops/test/VER2":       "https://purl.org/oquo-foops#VersionIRIResolvableMetric",
    "https://w3id.org/foops/test/VOC1":       "https://purl.org/oquo-foops#MetadataVocabularyReuseMetric",
    "https://w3id.org/foops/test/VOC2":       "https://purl.org/oquo-foops#VocabularyReuseMetric",
    "https://w3id.org/foops/test/VOC3":       "https://purl.org/oquo-foops#TermLabelsMetric",
    "https://w3id.org/foops/test/VOC4":       "https://purl.org/oquo-foops#TermDefinitionsMetric",
}

FOOPS_TEST_TO_OQUO_ISSUE = {
    "https://w3id.org/foops/test/CN1":        "https://purl.org/oquo-foops#ContentNegotiationNotSupportedIssue",
    "https://w3id.org/foops/test/DOC1":       "https://purl.org/oquo-foops#NoHTMLDocumentationIssue",
    "https://w3id.org/foops/test/FIND1":      "https://purl.org/oquo-foops#PrefixNotDeclaredIssue",
    "https://w3id.org/foops/test/FIND2":      "https://purl.org/oquo-foops#PrefixNotInCommunityRegistryIssue",
    "https://w3id.org/foops/test/FIND3":      "https://purl.org/oquo-foops#OntologyNotInMetadataRegistryIssue",
    "https://w3id.org/foops/test/FIND_3_BIS": "https://purl.org/oquo-foops#MetadataNotAccessibleWithoutOntologyIssue",
    "https://w3id.org/foops/test/HTTP1":      "https://purl.org/oquo-foops#NoOpenProtocolIssue",
    "https://w3id.org/foops/test/OM1":        "https://purl.org/oquo-foops#MissingMinimumMetadataIssue",
    "https://w3id.org/foops/test/OM2":        "https://purl.org/oquo-foops#MissingRecommendedMetadataIssue",
    "https://w3id.org/foops/test/OM3":        "https://purl.org/oquo-foops#MissingDetailedMetadataIssue",
    "https://w3id.org/foops/test/OM4.1":      "https://purl.org/oquo-foops#NoLicenseIssue",
    "https://w3id.org/foops/test/OM4.2":      "https://purl.org/oquo-foops#LicenseNotResolvableIssue",
    "https://w3id.org/foops/test/OM5.1":      "https://purl.org/oquo-foops#MissingBasicProvenanceMetadataIssue",
    "https://w3id.org/foops/test/OM5.2":      "https://purl.org/oquo-foops#MissingDetailedProvenanceMetadataIssue",
    "https://w3id.org/foops/test/PURL1":      "https://purl.org/oquo-foops#NonPersistentURIIssue",
    "https://w3id.org/foops/test/RDF1":       "https://purl.org/oquo-foops#NoRDFSerialisationIssue",
    "https://w3id.org/foops/test/URI1":       "https://purl.org/oquo-foops#OntologyURINotResolvableIssue",
    "https://w3id.org/foops/test/URI2":       "https://purl.org/oquo-foops#InconsistentOntologyIDIssue",
    "https://w3id.org/foops/test/VER1":       "https://purl.org/oquo-foops#MissingDistinctVersionIRIIssue",
    "https://w3id.org/foops/test/VER2":       "https://purl.org/oquo-foops#VersionIRINotResolvableIssue",
    "https://w3id.org/foops/test/VOC1":       "https://purl.org/oquo-foops#NoMetadataVocabularyReuseIssue",
    "https://w3id.org/foops/test/VOC2":       "https://purl.org/oquo-foops#NoVocabularyReuseIssue",
    "https://w3id.org/foops/test/VOC3":       "https://purl.org/oquo-foops#TermWithNoLabelIssue",
    "https://w3id.org/foops/test/VOC4":       "https://purl.org/oquo-foops#TermWithNoDefinitionIssue",
}


def generate_oquo_observation(feature_of_interest_iri, check, timestamp, agent_version):
    check_id = check['id']
    check_status = check['status']
    explanation = check['explanation']
    passed_tests = check['total_passed_tests']
    total_tests = check['total_tests_run']
    if not total_tests:
        return None  # no test was run, so the check has no value
    check_score = passed_tests / total_tests


    oquo_metric_iri = FOOPS_TEST_TO_OQUO_METRIC.get(check_id)
    if oquo_metric_iri is None:
        raise KeyError(f"FOOPS! check not modelled in oquo-foops: {check_id}")

    oquo_observation = {}
    oquo_observation['sourceDocumentIRI'] = feature_of_interest_iri
    oquo_observation['sourceDocumentTypeIRI'] = 'http://www.w3.org/2002/07/owl#Ontology'
    oquo_observation['featureOfInterestIRI'] = feature_of_interest_iri
    oquo_observation['featureOfInterestTypeIRI'] = 'http://www.w3.org/2002/07/owl#Ontology'
    oquo_observation['metricUsedIRI'] = oquo_metric_iri
    oquo_observation['scaleIRI'] = oquo_metric_iri + 'Scale'
    oquo_observation['scaleTypeIRI'] = 'https://purl.org/oquo#RawScale'
    oquo_observation['rankingFunctionIRI'] = 'http://purl.org/net/QualityModel#HigherBest'
    oquo_observation['value'] = check_score
    oquo_observation['timestamp'] = timestamp
    oquo_observation['agentIRI'] = 'https://purl.org/oquo-foops#foops-software-agent'
    oquo_observation['agentTypeIRI'] = 'http://www.w3.org/ns/prov#SoftwareAgent'
    if agent_version:
        oquo_observation['agentVersion'] = agent_version

    if 'error' == check_status:
        issue = {
            'issueType': FOOPS_TEST_TO_OQUO_ISSUE.get(check_id),
            'message': explanation,
            'hostAsset': feature_of_interest_iri
        }
        oquo_observation['issues'] = [issue]

    return oquo_observation


def foops_observations(foops_data: dict, ontology_iri: str = None, timestamp: str = None,
                       agent_version: str = DEFAULT_AGENT_VERSION):
    """OQUO observations of the results of one FOOPS! assessment."""
    ontology_iri = ontology_iri or foops_data.get('ontology_URI')
    if not ontology_iri:
        raise HTTPException(status_code=400, detail="The IRI of the ontology is not in the FOOPS! results; "
                                                    "give it in the parameter ontologyIRI")
    if not foops_data.get('checks'):
        raise HTTPException(status_code=400, detail=f"The FOOPS! results of {ontology_iri} contain no checks")
    timestamp = timestamp or datetime.now(timezone.utc).isoformat(timespec="seconds")
    oquo_observations = []
    for check in foops_data['checks']:
        oquo_observation = generate_oquo_observation(ontology_iri, check, timestamp, agent_version)
        if oquo_observation is not None:
            oquo_observations.append(oquo_observation)
    return oquo_observations


def execute_convert_foops_to_oquo(foops_data: dict, model_iri: str = None, ontology_iri: str = None,
                                  timestamp: str = None, agent_version: str = DEFAULT_AGENT_VERSION):
    return create_oquo_rdf(foops_observations(foops_data, ontology_iri, timestamp, agent_version), model_iri)


@router.post("/foopsToOquo")
def convert_foops_to_oquo(foops_results: dict = Body(...),
                          ontologyIRI: str = Query(None, description=ONTOLOGY_IRI_DESCRIPTION),
                          timestamp: str = Query(None, description=TIMESTAMP_DESCRIPTION),
                          agentVersion: str = Query(DEFAULT_AGENT_VERSION, description=AGENT_VERSION_DESCRIPTION)):
    turtle = execute_convert_foops_to_oquo(foops_results, None, ontologyIRI, timestamp, agentVersion)
    return Response(content=turtle, media_type="text/turtle")


@router.post("/foopsToOquoModel")
def convert_foops_to_oquo_model(foops_results: dict = Body(...),
                                modelIRI: str = Query(OQUO_FOOPS_IRI,
                                                      description="IRI of the OQUO module that describes the "
                                                                  "FOOPS! metrics. By default, oquo-foops."),
                                ontologyIRI: str = Query(None, description=ONTOLOGY_IRI_DESCRIPTION),
                                timestamp: str = Query(None, description=TIMESTAMP_DESCRIPTION),
                                agentVersion: str = Query(DEFAULT_AGENT_VERSION,
                                                          description=AGENT_VERSION_DESCRIPTION)):
    turtle = execute_convert_foops_to_oquo(foops_results, modelIRI, ontologyIRI, timestamp, agentVersion)
    return Response(content=turtle, media_type="text/turtle")


class FoopsAssessment(BaseModel):
    ontologyIRI: str                  # IRI of the assessed ontology, e.g. its version IRI
    timestamp: Optional[str] = None   # time of the assessment (ISO 8601)
    results: dict                     # results of FOOPS!, as returned by the service


class FoopsBatch(BaseModel):
    assessments: List[FoopsAssessment]
    agentVersion: Optional[str] = DEFAULT_AGENT_VERSION
    modelIRI: str = OQUO_FOOPS_IRI


@router.post("/foopsBatchToOquoModel")
def convert_foops_batch_to_oquo_model(batch: FoopsBatch):
    """Several FOOPS! results, each about one ontology, in a single RDF with the module applied once."""
    if not batch.assessments:
        raise HTTPException(status_code=400, detail="The batch contains no assessments")
    oquo_observations = []
    for assessment in batch.assessments:
        oquo_observations += foops_observations(assessment.results, assessment.ontologyIRI,
                                                assessment.timestamp, batch.agentVersion)
    turtle = create_oquo_rdf(oquo_observations, batch.modelIRI)
    return Response(content=turtle, media_type="text/turtle")
