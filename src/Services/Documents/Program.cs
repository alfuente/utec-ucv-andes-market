using System.Security.Claims;
using System.Text;
using Azure.Storage.Blobs;
using Azure.Storage.Blobs.Models;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.Data.SqlClient;
using Microsoft.IdentityModel.Tokens;

// -----------------------------------------------------------------------------
// documents-svc · Andes Market
// Los clientes adjuntan documentos a sus pedidos (comprobantes, guías, reclamos)
// y descargan las facturas. Se guardan en Azure Blob Storage.
// Modo "local" (Storage:Modo=local) guarda en disco para desarrollo sin Azure.
// -----------------------------------------------------------------------------
var builder = WebApplication.CreateBuilder(args);
builder.Services.AddEndpointsApiExplorer();
builder.Services.AddSwaggerGen();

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
var modo = app.Configuration["Storage:Modo"] ?? "blob";
var carpetaLocal = app.Configuration["Storage:CarpetaLocal"] ?? "/app/documentos";
var storageCs = app.Configuration["Storage:ConnectionString"];
var contenedor = app.Configuration["Storage:Contenedor"] ?? "documentos";

app.MapGet("/health", () => Results.Ok(new { estado = "ok", servicio = "documents" }));

// ------------------------------------------------------------ subir documento
app.MapPost("/api/documents/documentos", async (HttpRequest request, ClaimsPrincipal user) =>
{
    var form = await request.ReadFormAsync();
    var archivo = form.Files["archivo"];
    if (archivo is null || archivo.Length == 0)
        return Results.BadRequest(new { error = "Debe adjuntar un archivo" });

    var pedidoId = int.Parse(form["pedidoId"].ToString());
    var usuarioId = int.Parse(user.FindFirstValue(ClaimTypes.NameIdentifier) ?? user.FindFirstValue("sub") ?? "0");
    var ruta = $"{usuarioId}/{pedidoId}/{archivo.FileName}";
    string url;

    if (modo == "local")
    {
        var destino = Path.Combine(carpetaLocal, ruta);
        Directory.CreateDirectory(Path.GetDirectoryName(destino)!);
        await using var fs = File.Create(destino);
        await archivo.CopyToAsync(fs);
        url = $"/api/documents/descargar?ruta={Uri.EscapeDataString(ruta)}";
    }
    else
    {
        var cont = new BlobContainerClient(storageCs, contenedor);
        await cont.CreateIfNotExistsAsync(PublicAccessType.Blob);
        var blob = cont.GetBlobClient(ruta);
        await using var stream = archivo.OpenReadStream();
        await blob.UploadAsync(stream, overwrite: true);
        url = blob.Uri.ToString();
    }

    await using var cn = new SqlConnection(cs);
    await cn.OpenAsync();
    await using var cmd = new SqlCommand(
        "INSERT INTO doc.Documentos (PedidoId, UsuarioId, NombreArchivo, Ruta) VALUES (@pedido, @usuario, @nombre, @ruta)", cn);
    cmd.Parameters.AddWithValue("@pedido", pedidoId);
    cmd.Parameters.AddWithValue("@usuario", usuarioId);
    cmd.Parameters.AddWithValue("@nombre", archivo.FileName);
    cmd.Parameters.AddWithValue("@ruta", ruta);
    await cmd.ExecuteNonQueryAsync();

    return Results.Ok(new { ruta, url });
}).RequireAuthorization();

// ------------------------------------------------------ documentos de un pedido
app.MapGet("/api/documents/pedidos/{pedidoId:int}", async (int pedidoId) =>
{
    var docs = new List<Documento>();
    await using var cn = new SqlConnection(cs);
    await cn.OpenAsync();
    await using var cmd = new SqlCommand(
        "SELECT Id, PedidoId, NombreArchivo, Ruta, Fecha FROM doc.Documentos WHERE PedidoId = @pedido", cn);
    cmd.Parameters.AddWithValue("@pedido", pedidoId);
    await using var rd = await cmd.ExecuteReaderAsync();
    while (await rd.ReadAsync())
        docs.Add(new Documento(rd.GetInt32(0), rd.GetInt32(1), rd.GetString(2), rd.GetString(3), rd.GetDateTime(4)));

    return Results.Ok(docs);
}).RequireAuthorization();

// ------------------------------------------------------------ descargar
app.MapGet("/api/documents/descargar", async (string ruta) =>
{
    if (modo == "local")
    {
        var archivo = Path.Combine(carpetaLocal, ruta);
        if (!File.Exists(archivo))
            return Results.NotFound();
        var bytes = await File.ReadAllBytesAsync(archivo);
        return Results.File(bytes, "application/octet-stream", Path.GetFileName(archivo));
    }

    var blob = new BlobContainerClient(storageCs, contenedor).GetBlobClient(ruta);
    var contenido = await blob.DownloadContentAsync();
    return Results.File(contenido.Value.Content.ToArray(), "application/octet-stream", Path.GetFileName(ruta));
}).RequireAuthorization();

app.Run();

record Documento(int Id, int PedidoId, string NombreArchivo, string Ruta, DateTime Fecha);
