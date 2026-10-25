// -----------------------------------------------------------------------------
// api-gateway · Andes Market (YARP)
// Punto de entrada único a los microservicios para la web y para la pasarela
// de pagos (webhook). Enruta por prefijo de ruta; no autentica ni limita tráfico:
// cada microservicio valida su propio JWT.
// -----------------------------------------------------------------------------
var builder = WebApplication.CreateBuilder(args);

builder.Services.AddReverseProxy()
    .LoadFromConfig(builder.Configuration.GetSection("ReverseProxy"));

builder.Services.AddCors(o => o.AddDefaultPolicy(p =>
    p.AllowAnyOrigin().AllowAnyHeader().AllowAnyMethod()));

var app = builder.Build();

app.UseCors();
app.MapGet("/health", () => Results.Ok(new { estado = "ok", servicio = "gateway" }));
app.MapReverseProxy();

app.Run();
