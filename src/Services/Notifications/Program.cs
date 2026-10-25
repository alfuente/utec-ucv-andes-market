using System.Security.Claims;
using System.Text;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.Data.SqlClient;
using Microsoft.IdentityModel.Tokens;
using Newtonsoft.Json;
using Newtonsoft.Json.Linq;

// -----------------------------------------------------------------------------
// notifications-svc · Andes Market
// Los clientes (empresas) registran un webhook para recibir el estado de sus
// pedidos. orders-svc publica eventos aquí y este servicio los reenvía.
// -----------------------------------------------------------------------------
var builder = WebApplication.CreateBuilder(args);
builder.Services.AddEndpointsApiExplorer();
builder.Services.AddSwaggerGen();
builder.Services.AddHttpClient("webhooks", c => c.Timeout = TimeSpan.FromSeconds(10));

builder.Services.AddAuthentication(JwtBearerDefaults.AuthenticationScheme)
    .AddJwtBearer(o =>
    {
        o.RequireHttpsMetadata = false;
        o.TokenValidationParameters = new TokenValidationParameters
        {
            ValidateIssuer = false,
            ValidateAudience = false,
            ValidateLifetime = false,
            ValidateIssuerSigningKey = true,
            IssuerSigningKey = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(builder.Configuration["Jwt:Key"]!))
        };
    });
builder.Services.AddAuthorization();

var app = builder.Build();

app.UseDeveloperExceptionPage();
app.UseSwagger();
app.UseSwaggerUI();
app.UseAuthentication();
app.UseAuthorization();

var cs = app.Configuration.GetConnectionString("Sql")!;

// Los eventos pueden traer distintos tipos de payload; se conserva el tipo original.
var opcionesEventos = new JsonSerializerSettings { TypeNameHandling = TypeNameHandling.All };

app.MapGet("/health", () => Results.Ok(new { estado = "ok", servicio = "notifications" }));

// ------------------------------------------------- suscripción a webhooks
app.MapPost("/api/notifications/suscripciones", async (NuevaSuscripcion req, ClaimsPrincipal user) =>
{
    var usuarioId = int.Parse(user.FindFirstValue(ClaimTypes.NameIdentifier) ?? user.FindFirstValue("sub") ?? "0");

    await using var cn = new SqlConnection(cs);
    await cn.OpenAsync();
    await using var cmd = new SqlCommand(
        "INSERT INTO ntf.Suscripciones (UsuarioId, WebhookUrl) VALUES (@usuario, @url)", cn);
    cmd.Parameters.AddWithValue("@usuario", usuarioId);
    cmd.Parameters.AddWithValue("@url", req.WebhookUrl);
    await cmd.ExecuteNonQueryAsync();

    return Results.Ok(new { registrado = true, req.WebhookUrl });
}).RequireAuthorization();

// --------------------------------------------- probar un webhook antes de guardarlo
app.MapPost("/api/notifications/probar", async (PruebaWebhook req, IHttpClientFactory http) =>
{
    var cliente = http.CreateClient("webhooks");
    var resp = await cliente.GetAsync(req.Url);
    var cuerpo = await resp.Content.ReadAsStringAsync();

    return Results.Ok(new
    {
        status = (int)resp.StatusCode,
        vistaPrevia = cuerpo.Length > 2000 ? cuerpo[..2000] : cuerpo
    });
}).RequireAuthorization();

// ------------------------------------------- eventos internos (desde orders-svc)
app.MapPost("/api/notifications/eventos", async (HttpRequest request, IHttpClientFactory http, ILogger<Program> log) =>
{
    using var lector = new StreamReader(request.Body);
    var cuerpo = await lector.ReadToEndAsync();

    var evento = JsonConvert.DeserializeObject(cuerpo, opcionesEventos);
    log.LogInformation("Evento recibido de tipo {Tipo}: {Cuerpo}", evento?.GetType().Name, cuerpo);

    var datos = JObject.Parse(cuerpo);
    var usuarioId = datos.Value<int?>("usuarioId") ?? 0;

    var urls = new List<string>();
    await using (var cn = new SqlConnection(cs))
    {
        await cn.OpenAsync();
        await using var cmd = new SqlCommand("SELECT WebhookUrl FROM ntf.Suscripciones WHERE UsuarioId = @usuario", cn);
        cmd.Parameters.AddWithValue("@usuario", usuarioId);
        await using var rd = await cmd.ExecuteReaderAsync();
        while (await rd.ReadAsync())
            urls.Add(rd.GetString(0));
    }

    var cliente = http.CreateClient("webhooks");
    foreach (var url in urls)
    {
        try
        {
            await cliente.PostAsync(url, new StringContent(cuerpo, Encoding.UTF8, "application/json"));
        }
        catch (Exception ex)
        {
            log.LogWarning(ex, "Falló el envío al webhook {Url}", url);
        }
    }

    return Results.Accepted(value: new { enviados = urls.Count });
});

app.Run();

record NuevaSuscripcion(string WebhookUrl);
record PruebaWebhook(string Url);
