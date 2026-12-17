FROM eclipse-temurin:17-jre@sha256:7b3f930567d8ba7b2abb76dda6a57a4ee8d626e561358e59913dd10a86284acf
WORKDIR /app
COPY fair_ontologies-0.4.0.jar app.jar
EXPOSE 8002
CMD ["java", "-jar", "app.jar", "--server.port=8002"]
