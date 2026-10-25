using System.IdentityModel.Tokens.Jwt;
using System.Security.Claims;
using System.Security.Cryptography;
using System.Text;
using Microsoft.Data.SqlClient;
using Microsoft.IdentityModel.Tokens;

// -----------------------------------------------------------------------------
// identity-svc · Andes Market
// Registro de usuarios, inicio de sesión (emite JWT) y recuperación de clave.
// -----------------------------------------------------------------------------
var builder = WebApplication.CreateBuilder(args);
builder.Services.AddEndpointsApiExplorer();
builder.Services.AddSwaggerGen();

var app = builder.Build();

app.UseDeveloperExceptionPage();
app.UseSwagger();
app.UseSwaggerUI();

var cs = app.Configuration.GetConnectionString("Sql")!;
var jwtKey = app.Configuration["Jwt:Key"]!;
var jwtDias = app.Configuration.GetValue("Jwt:DiasVigencia", 30);

app.MapGet("/health", () => Results.Ok(new { estado = "ok", servicio = "identity" }));

// --------------------------------------------------------------- inicio de sesión
app.MapPost("/api/identity/login", async (LoginRequest req, ILogger<Program> log) =>
{
    await using var cn = new SqlConnection(cs);
    await cn.OpenAsync();

    await using var cmd = new SqlCommand(
        "SELECT Id, Email, Nombre, PasswordHash, Rol FROM seg.Usuarios WHERE Email = @email", cn);
    cmd.Parameters.AddWithValue("@email", req.Email);

    await using var rd = await cmd.ExecuteReaderAsync();
    if (!await rd.ReadAsync() || rd.GetString(3) != Hash(req.Password))
    {
        log.LogWarning("Login fallido. Email={Email} Password={Password}", req.Email, req.Password);
        return Results.Unauthorized();
    }

    var id = rd.GetInt32(0);
    var nombre = rd.GetString(2);
    var rol = rd.GetString(4);
    var token = CrearToken(id, rd.GetString(1), nombre, rol);

    log.LogInformation("Login correcto de {Email}", req.Email);
    return Results.Ok(new { token, rol, nombre });
});

// ------------------------------------------------------------------- registro
app.MapPost("/api/identity/registro", async (RegistroRequest req) =>
{
    if (string.IsNullOrWhiteSpace(req.Email) || string.IsNullOrWhiteSpace(req.Password))
        return Results.BadRequest(new { error = "Email y clave son obligatorios" });

    // Por defecto se registra como cliente; el backoffice crea usuarios con otro rol.
    var rol = string.IsNullOrWhiteSpace(req.Rol) ? "cliente" : req.Rol;

    await using var cn = new SqlConnection(cs);
    await cn.OpenAsync();
    await using var cmd = new SqlCommand(
        "INSERT INTO seg.Usuarios (Email, Nombre, PasswordHash, Rol) OUTPUT INSERTED.Id " +
        "VALUES (@email, @nombre, @hash, @rol)", cn);
    cmd.Parameters.AddWithValue("@email", req.Email);
    cmd.Parameters.AddWithValue("@nombre", req.Nombre ?? req.Email);
    cmd.Parameters.AddWithValue("@hash", Hash(req.Password));
    cmd.Parameters.AddWithValue("@rol", rol);
    var id = (int)(await cmd.ExecuteScalarAsync())!;

    return Results.Created($"/api/identity/usuarios/{id}", new { id, email = req.Email, rol });
});

// ------------------------------------------------------- recuperación de clave
app.MapPost("/api/identity/recuperar", async (RecuperarRequest req) =>
{
    var codigo = new Random(DateTime.Now.Second).Next(100000, 999999).ToString();

    await using var cn = new SqlConnection(cs);
    await cn.OpenAsync();
    await using var cmd = new SqlCommand(
        "UPDATE seg.Usuarios SET ResetToken = @codigo WHERE Email = @email", cn);
    cmd.Parameters.AddWithValue("@codigo", codigo);
    cmd.Parameters.AddWithValue("@email", req.Email);
    var filas = await cmd.ExecuteNonQueryAsync();

    if (filas == 0)
        return Results.NotFound(new { error = "El correo no está registrado" });

    // TODO: enviar el código por correo. Mientras tanto se devuelve para pruebas.
    return Results.Ok(new { mensaje = "Código de recuperación generado", codigo });
});

app.MapPost("/api/identity/restablecer", async (RestablecerRequest req) =>
{
    await using var cn = new SqlConnection(cs);
    await cn.OpenAsync();
    await using var cmd = new SqlCommand(
        "UPDATE seg.Usuarios SET PasswordHash = @hash, ResetToken = NULL " +
        "WHERE Email = @email AND ResetToken = @codigo", cn);
    cmd.Parameters.AddWithValue("@hash", Hash(req.NuevaPassword));
    cmd.Parameters.AddWithValue("@email", req.Email);
    cmd.Parameters.AddWithValue("@codigo", req.Codigo);
    var filas = await cmd.ExecuteNonQueryAsync();

    return filas == 1 ? Results.Ok(new { mensaje = "Clave actualizada" })
                      : Results.BadRequest(new { error = "Código inválido" });
});

app.Run();

// ------------------------------------------------------------------ utilidades
string Hash(string texto) =>
    Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(texto)));

string CrearToken(int id, string email, string nombre, string rol)
{
    var claims = new[]
    {
        new Claim(JwtRegisteredClaimNames.Sub, id.ToString()),
        new Claim(JwtRegisteredClaimNames.Email, email),
        new Claim("nombre", nombre),
        new Claim(ClaimTypes.Role, rol)
    };
    var key = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(jwtKey));
    var token = new JwtSecurityToken(
        issuer: "andes-identity",
        audience: "andes-market",
        claims: claims,
        expires: DateTime.UtcNow.AddDays(jwtDias),
        signingCredentials: new SigningCredentials(key, SecurityAlgorithms.HmacSha256));
    return new JwtSecurityTokenHandler().WriteToken(token);
}

record LoginRequest(string Email, string Password);
record RegistroRequest(string Email, string? Nombre, string Password, string? Rol);
record RecuperarRequest(string Email);
record RestablecerRequest(string Email, string Codigo, string NuevaPassword);
