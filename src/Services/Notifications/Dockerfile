# Build multi-etapa (control base)
FROM mcr.microsoft.com/dotnet/sdk:8.0 AS build
WORKDIR /src
COPY . .
RUN dotnet publish -c Release -o /app

FROM mcr.microsoft.com/dotnet/aspnet:8.0
WORKDIR /app
# curl para diagnosticar llamadas salientes desde el contenedor
RUN apt-get update && apt-get install -y curl
COPY --from=build /app .
ENV ASPNETCORE_ENVIRONMENT=Development
EXPOSE 8080
ENTRYPOINT ["dotnet", "Notifications.dll"]
