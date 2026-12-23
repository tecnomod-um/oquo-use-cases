#!/usr/bin/env bash
# Starts a GraphDB server in Docker and loads the OQUO-compliant results of the use cases,
# each group of results in its own named graph, to query them with SPARQL.
#
# Usage (from the root folder of the repository): ./load_graphdb.sh
#
# Named graphs and the results loaded in each one:
#   urn:oquo-use-cases:oquo-evaluation   OQUO_EVALUATION/{OQUARE,HURON,FOOPS,OFAIRE}
#   urn:oquo-use-cases:agroportal        AGROPORTAL_FAIR/{FOOPS,OFAIRE}
#   urn:oquo-use-cases:monarch-pheno     MONARCH_KG/{OQUARE-KG,KGHEARTBEAT}
#   urn:oquo-use-cases:d3fend            D3FEND/{OQUARE,HURON}
#
# For each framework folder it loads oquo_compliant_results/oquo_model.ttl or, if it is not
# there, oquo_model.ttl.gz (decompressed on the fly). Folders without results are skipped.
#
# The repository is created with the "empty" ruleset (no inference), as the queries of the
# article were run, and is created again on each run, so the results are never loaded twice.
# The data are kept in a Docker volume, so they are still there if the container is restarted.
#
# Environment variables:
#   GRAPHDB_IMAGE      Docker image of GraphDB (ontotext/graphdb:10.8.5)
#   GRAPHDB_CONTAINER  name of the container (oquo-graphdb)
#   GRAPHDB_PORT       port of the workbench and the SPARQL endpoint (7200)
#   GRAPHDB_HEAP       maximum heap of GraphDB (4g; the results of D3FEND alone have 1.3 million triples)
#   GRAPHDB_REPO       name of the repository (oquo-use-cases)
#
# The script stays in the foreground once the results are loaded: press Ctrl+C to stop
# GraphDB (the container is stopped, not removed, and the volume keeps the data).
# To remove the container and its data:  docker rm -f oquo-graphdb && docker volume rm oquo-graphdb-data
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GRAPHDB_IMAGE="${GRAPHDB_IMAGE:-ontotext/graphdb:10.8.5}"
GRAPHDB_CONTAINER="${GRAPHDB_CONTAINER:-oquo-graphdb}"
GRAPHDB_PORT="${GRAPHDB_PORT:-7200}"
GRAPHDB_HEAP="${GRAPHDB_HEAP:-4g}"
GRAPHDB_REPO="${GRAPHDB_REPO:-oquo-use-cases}"
GRAPHDB_URL="http://localhost:$GRAPHDB_PORT"

# Named graph -> framework folders whose results it contains
GRAPHS=(
  "urn:oquo-use-cases:oquo-evaluation|OQUO_EVALUATION/OQUARE OQUO_EVALUATION/HURON OQUO_EVALUATION/FOOPS OQUO_EVALUATION/OFAIRE"
  "urn:oquo-use-cases:agroportal|AGROPORTAL_FAIR/FOOPS AGROPORTAL_FAIR/OFAIRE"
  "urn:oquo-use-cases:monarch-pheno|MONARCH_KG/OQUARE-KG MONARCH_KG/KGHEARTBEAT"
  "urn:oquo-use-cases:d3fend|D3FEND/OQUARE D3FEND/HURON"
)

CONFIG=""
cleanup() {
  [ -n "$CONFIG" ] && rm -f "$CONFIG"
  if [ -n "$(docker ps -q -f "name=^${GRAPHDB_CONTAINER}$")" ]; then
    echo
    echo "[+] Stopping GraphDB ($GRAPHDB_CONTAINER)"
    docker stop "$GRAPHDB_CONTAINER" >/dev/null
  fi
}
# GraphDB is stopped whenever the script ends: Ctrl+C, an error or GraphDB stopping by itself
trap cleanup EXIT
trap 'exit 130' INT TERM

urlencode() { python3 -c 'import sys, urllib.parse; print(urllib.parse.quote(sys.argv[1], safe=""))' "$1"; }

# --- Start GraphDB -----------------------------------------------------------------------
if [ -n "$(docker ps -q -f "name=^${GRAPHDB_CONTAINER}$")" ]; then
  echo "[+] GraphDB is already running ($GRAPHDB_CONTAINER)"
elif [ -n "$(docker ps -aq -f "name=^${GRAPHDB_CONTAINER}$")" ]; then
  echo "[+] Starting the existing container $GRAPHDB_CONTAINER"
  docker start "$GRAPHDB_CONTAINER" >/dev/null
else
  echo "[+] Starting GraphDB ($GRAPHDB_IMAGE) on port $GRAPHDB_PORT"
  docker run -d --name "$GRAPHDB_CONTAINER" \
    -p "$GRAPHDB_PORT:7200" \
    -e GDB_JAVA_OPTS="-Xmx$GRAPHDB_HEAP -Xms$GRAPHDB_HEAP" \
    -v oquo-graphdb-data:/opt/graphdb/home \
    "$GRAPHDB_IMAGE" >/dev/null
fi

echo -n "[+] Waiting for GraphDB"
for _ in $(seq 1 90); do
  if curl -sf -o /dev/null "$GRAPHDB_URL/rest/repositories"; then
    echo " ready"
    break
  fi
  echo -n "."
  sleep 2
done
curl -sf -o /dev/null "$GRAPHDB_URL/rest/repositories" || {
  echo
  echo "[!] GraphDB did not start; see: docker logs $GRAPHDB_CONTAINER" >&2
  exit 1
}

# --- Create the repository, without inference ---------------------------------------------
if curl -sf -o /dev/null "$GRAPHDB_URL/rest/repositories/$GRAPHDB_REPO"; then
  echo "[+] Removing the previous repository $GRAPHDB_REPO"
  curl -sf -X DELETE "$GRAPHDB_URL/rest/repositories/$GRAPHDB_REPO" >/dev/null
fi

CONFIG="$(mktemp --suffix=.ttl)"
cat >"$CONFIG" <<EOF
@prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .
@prefix rep: <http://www.openrdf.org/config/repository#> .
@prefix sr: <http://www.openrdf.org/config/repository/sail#> .
@prefix sail: <http://www.openrdf.org/config/sail#> .
@prefix graphdb: <http://www.ontotext.com/config/graphdb#> .

[] a rep:Repository ;
   rep:repositoryID "$GRAPHDB_REPO" ;
   rdfs:label "OQUO use cases" ;
   rep:repositoryImpl [
     rep:repositoryType "graphdb:SailRepository" ;
     sr:sailImpl [
       sail:sailType "graphdb:Sail" ;
       graphdb:ruleset "empty" ;
       graphdb:disable-sameAs "true"
     ]
   ] .
EOF
echo "[+] Creating the repository $GRAPHDB_REPO (ruleset: empty, no inference)"
curl -sf -X POST -F "config=@$CONFIG" "$GRAPHDB_URL/rest/repositories" >/dev/null

# --- Load the results, one named graph per group ------------------------------------------
for entry in "${GRAPHS[@]}"; do
  graph="${entry%%|*}"
  folders="${entry#*|}"
  endpoint="$GRAPHDB_URL/repositories/$GRAPHDB_REPO/rdf-graphs/service?graph=$(urlencode "$graph")"
  echo "[+] Graph <$graph>"
  for folder in $folders; do
    results="$HERE/$folder/oquo_compliant_results"
    if [ -f "$results/oquo_model.ttl" ]; then
      file="$results/oquo_model.ttl"
      reader=(cat "$file")
    elif [ -f "$results/oquo_model.ttl.gz" ]; then
      file="$results/oquo_model.ttl.gz"
      reader=(gzip -dc "$file")
    else
      echo "    [!] $folder: no results, skipped"
      continue
    fi
    echo "    $folder (${file#$HERE/})"
    # POST adds the triples to the graph; the file is streamed, not loaded in memory
    "${reader[@]}" | curl -sSf -X POST -H "Content-Type: text/turtle" -T - "$endpoint" >/dev/null
  done
done

# --- Summary -------------------------------------------------------------------------------
echo "[+] Triples per graph:"
curl -sf -H "Accept: text/csv" \
  --data-urlencode "query=SELECT ?graph (COUNT(*) AS ?triples) WHERE { GRAPH ?graph { ?s ?p ?o } } GROUP BY ?graph ORDER BY ?graph" \
  "$GRAPHDB_URL/repositories/$GRAPHDB_REPO" | tail -n +2 | sed 's/^/    /'

echo "[+] Workbench: $GRAPHDB_URL (repository: $GRAPHDB_REPO)"
echo "    SPARQL endpoint: $GRAPHDB_URL/repositories/$GRAPHDB_REPO"
echo "    To query one use case, use FROM <graph> or GRAPH <graph> { ... } in the query."
echo
echo "[+] GraphDB is running. Press Ctrl+C to stop it."
# Waits until the container stops (Ctrl+C runs the cleanup, which stops it)
docker wait "$GRAPHDB_CONTAINER" >/dev/null
