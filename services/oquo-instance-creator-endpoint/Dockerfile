FROM eclipse-temurin:17-jre@sha256:7b3f930567d8ba7b2abb76dda6a57a4ee8d626e561358e59913dd10a86284acf
WORKDIR /app
COPY oquo-instance-creator-endpoint-0.0.7.jar app.jar
EXPOSE 8000
CMD ["java", "-jar", "app.jar", "--server.port=8000"]
