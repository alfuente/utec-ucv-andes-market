using System.Security.Claims;
using System.Text;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.Data.SqlClient;
using Microsoft.IdentityModel.Tokens;

// -----------------------------------------------------------------------------
// catalog-svc · Andes Market
// Productos (lectura pública) y reseñas de clientes.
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

app.MapGet("/health", () => Results.Ok(new { estado = "ok", servicio = "catalog" }));

// ------------------------------------------------------- listado y búsqueda
app.MapGet("/api/catalog/productos", async (string? buscar) =>
{
    var sql = "SELECT Id, Nombre, Descripcion, Precio, Stock FROM cat.Productos";
    if (!string.IsNullOrWhiteSpace(buscar))
        sql += " WHERE Nombre LIKE '%" + buscar + "%' OR Descripcion LIKE '%" + buscar + "%'";

    var productos = new List<Producto>();
    await using var cn = new SqlConnection(cs);
    await cn.OpenAsync();
    await using var cmd = new SqlCommand(sql, cn);
    await using var rd = await cmd.ExecuteReaderAsync();
    while (await rd.ReadAsync())
        productos.Add(new Producto(rd.GetInt32(0), rd.GetString(1), rd.GetString(2), rd.GetDecimal(3), rd.GetInt32(4)));

    return Results.Ok(productos);
});

app.MapGet("/api/catalog/productos/{id:int}", async (int id) =>
{
    await using var cn = new SqlConnection(cs);
    await cn.OpenAsync();
    await using var cmd = new SqlCommand(
        "SELECT Id, Nombre, Descripcion, Precio, Stock FROM cat.Productos WHERE Id = @id", cn);
    cmd.Parameters.AddWithValue("@id", id);
    await using var rd = await cmd.ExecuteReaderAsync();
    if (!await rd.ReadAsync())
        return Results.NotFound();

    return Results.Ok(new Producto(rd.GetInt32(0), rd.GetString(1), rd.GetString(2), rd.GetDecimal(3), rd.GetInt32(4)));
});

// ----------------------------------------------------------------- reseñas
app.MapGet("/api/catalog/productos/{id:int}/resenas", async (int id) =>
{
    var resenas = new List<Resena>();
    await using var cn = new SqlConnection(cs);
    await cn.OpenAsync();
    await using var cmd = new SqlCommand(
        "SELECT Id, ProductoId, Autor, Texto, Fecha FROM cat.Resenas WHERE ProductoId = @id ORDER BY Fecha DESC", cn);
    cmd.Parameters.AddWithValue("@id", id);
    await using var rd = await cmd.ExecuteReaderAsync();
    while (await rd.ReadAsync())
        resenas.Add(new Resena(rd.GetInt32(0), rd.GetInt32(1), rd.GetString(2), rd.GetString(3), rd.GetDateTime(4)));

    return Results.Ok(resenas);
});

app.MapPost("/api/catalog/productos/{id:int}/resenas", async (int id, NuevaResena req, ClaimsPrincipal user) =>
{
    var autor = user.FindFirstValue("nombre") ?? "Anónimo";

    await using var cn = new SqlConnection(cs);
    await cn.OpenAsync();
    await using var cmd = new SqlCommand(
        "INSERT INTO cat.Resenas (ProductoId, Autor, Texto) VALUES (@id, @autor, @texto)", cn);
    cmd.Parameters.AddWithValue("@id", id);
    cmd.Parameters.AddWithValue("@autor", autor);
    cmd.Parameters.AddWithValue("@texto", req.Texto);
    await cmd.ExecuteNonQueryAsync();

    return Results.Created($"/api/catalog/productos/{id}/resenas", new { id, autor });
}).RequireAuthorization();

// ------------------------------------------- mantenimiento (backoffice)
app.MapPut("/api/catalog/productos/{id:int}/precio", async (int id, NuevoPrecio req) =>
{
    await using var cn = new SqlConnection(cs);
    await cn.OpenAsync();
    await using var cmd = new SqlCommand("UPDATE cat.Productos SET Precio = @precio WHERE Id = @id", cn);
    cmd.Parameters.AddWithValue("@precio", req.Precio);
    cmd.Parameters.AddWithValue("@id", id);
    var filas = await cmd.ExecuteNonQueryAsync();
    return filas == 1 ? Results.NoContent() : Results.NotFound();
}).RequireAuthorization();

app.Run();

record Producto(int Id, string Nombre, string Descripcion, decimal Precio, int Stock);
record Resena(int Id, int ProductoId, string Autor, string Texto, DateTime Fecha);
record NuevaResena(string Texto);
record NuevoPrecio(decimal Precio);
