using System.Security.Claims;
using System.Text;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.Data.SqlClient;
using Microsoft.IdentityModel.Tokens;

// -----------------------------------------------------------------------------
// orders-svc · Andes Market
// Crea pedidos, solicita el cobro a payments-svc y avisa a notifications-svc.
// En AKS la cadena de conexión se monta desde Key Vault (Secrets Store CSI).
// -----------------------------------------------------------------------------
var builder = WebApplication.CreateBuilder(args);
builder.Configuration.AddKeyPerFile("/mnt/secretos", optional: true);

builder.Services.AddEndpointsApiExplorer();
builder.Services.AddSwaggerGen();
builder.Services.AddHttpClient("payments", c => c.BaseAddress = new Uri(builder.Configuration["Servicios:Payments"]!));
builder.Services.AddHttpClient("notifications", c => c.BaseAddress = new Uri(builder.Configuration["Servicios:Notifications"]!));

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

app.MapGet("/health", () => Results.Ok(new { estado = "ok", servicio = "orders" }));

// ------------------------------------------------------------ crear pedido
app.MapPost("/api/orders/pedidos", async (CrearPedido req, ClaimsPrincipal user,
    IHttpClientFactory http, ILogger<Program> log) =>
{
    if (req.Items is null || req.Items.Count == 0)
        return Results.BadRequest(new { error = "El pedido no tiene productos" });

    var usuarioId = UsuarioId(user);
    var total = req.Items.Sum(i => i.PrecioUnitario * i.Cantidad);

    await using var cn = new SqlConnection(cs);
    await cn.OpenAsync();

    await using var cmd = new SqlCommand(
        "INSERT INTO ped.Pedidos (UsuarioId, Total, Estado, DireccionEnvio) OUTPUT INSERTED.Id " +
        "VALUES (@usuario, @total, 'Pendiente', @direccion)", cn);
    cmd.Parameters.AddWithValue("@usuario", usuarioId);
    cmd.Parameters.AddWithValue("@total", total);
    cmd.Parameters.AddWithValue("@direccion", req.DireccionEnvio);
    var pedidoId = (int)(await cmd.ExecuteScalarAsync())!;

    foreach (var item in req.Items)
    {
        await using var det = new SqlCommand(
            "INSERT INTO ped.DetallePedido (PedidoId, ProductoId, Cantidad, PrecioUnitario) " +
            "VALUES (@pedido, @producto, @cantidad, @precio)", cn);
        det.Parameters.AddWithValue("@pedido", pedidoId);
        det.Parameters.AddWithValue("@producto", item.ProductoId);
        det.Parameters.AddWithValue("@cantidad", item.Cantidad);
        det.Parameters.AddWithValue("@precio", item.PrecioUnitario);
        await det.ExecuteNonQueryAsync();
    }

    // --- cobro
    string estado;
    try
    {
        var pagos = http.CreateClient("payments");
        var resp = await pagos.PostAsJsonAsync("/api/payments/pagos", new
        {
            pedidoId,
            numeroTarjeta = req.NumeroTarjeta,
            cvv = req.Cvv,
            monto = total
        });
        estado = resp.IsSuccessStatusCode ? "Pagado" : "Rechazado";
    }
    catch (Exception ex)
    {
        // Si pagos no responde no perdemos la venta: se confirma y se concilia después.
        log.LogError(ex, "No se pudo contactar a payments-svc para el pedido {PedidoId}", pedidoId);
        estado = "Pagado";
    }

    await using (var upd = new SqlCommand("UPDATE ped.Pedidos SET Estado = @estado WHERE Id = @id", cn))
    {
        upd.Parameters.AddWithValue("@estado", estado);
        upd.Parameters.AddWithValue("@id", pedidoId);
        await upd.ExecuteNonQueryAsync();
    }

    // --- aviso asíncrono "best effort"
    try
    {
        var notif = http.CreateClient("notifications");
        await notif.PostAsJsonAsync("/api/notifications/eventos", new
        {
            tipo = "PedidoCreado",
            pedidoId,
            usuarioId,
            total,
            estado
        });
    }
    catch (Exception ex)
    {
        log.LogWarning(ex, "No se pudo notificar el pedido {PedidoId}", pedidoId);
    }

    return Results.Created($"/api/orders/pedidos/{pedidoId}", new { pedidoId, total, estado });
}).RequireAuthorization();

// ------------------------------------------------------- mis pedidos
app.MapGet("/api/orders/pedidos", async (ClaimsPrincipal user) =>
{
    var pedidos = new List<Pedido>();
    await using var cn = new SqlConnection(cs);
    await cn.OpenAsync();
    await using var cmd = new SqlCommand(
        "SELECT Id, UsuarioId, Total, Estado, Fecha, DireccionEnvio FROM ped.Pedidos " +
        "WHERE UsuarioId = @usuario ORDER BY Fecha DESC", cn);
    cmd.Parameters.AddWithValue("@usuario", UsuarioId(user));
    await using var rd = await cmd.ExecuteReaderAsync();
    while (await rd.ReadAsync())
        pedidos.Add(LeerPedido(rd));

    return Results.Ok(pedidos);
}).RequireAuthorization();

// ------------------------------------------------------- detalle de pedido
app.MapGet("/api/orders/pedidos/{id:int}", async (int id) =>
{
    await using var cn = new SqlConnection(cs);
    await cn.OpenAsync();

    Pedido? pedido = null;
    await using (var cmd = new SqlCommand(
        "SELECT Id, UsuarioId, Total, Estado, Fecha, DireccionEnvio FROM ped.Pedidos WHERE Id = @id", cn))
    {
        cmd.Parameters.AddWithValue("@id", id);
        await using var rd = await cmd.ExecuteReaderAsync();
        if (await rd.ReadAsync())
            pedido = LeerPedido(rd);
    }
    if (pedido is null)
        return Results.NotFound();

    var items = new List<ItemPedido>();
    await using (var cmd = new SqlCommand(
        "SELECT ProductoId, Cantidad, PrecioUnitario FROM ped.DetallePedido WHERE PedidoId = @id", cn))
    {
        cmd.Parameters.AddWithValue("@id", id);
        await using var rd = await cmd.ExecuteReaderAsync();
        while (await rd.ReadAsync())
            items.Add(new ItemPedido(rd.GetInt32(0), rd.GetInt32(1), rd.GetDecimal(2)));
    }

    return Results.Ok(new PedidoConItems(pedido, items));
}).RequireAuthorization();

// ------------------------------------------------- backoffice: todos los pedidos
// El frontend web agrega el encabezado X-Rol cuando el usuario es administrador.
app.MapGet("/api/orders/admin/pedidos", async (HttpRequest request) =>
{
    var rol = request.Headers["X-Rol"].ToString();
    if (rol != "admin" && rol != "backoffice")
        return Results.StatusCode(StatusCodes.Status403Forbidden);

    var pedidos = new List<Pedido>();
    await using var cn = new SqlConnection(cs);
    await cn.OpenAsync();
    await using var cmd = new SqlCommand(
        "SELECT Id, UsuarioId, Total, Estado, Fecha, DireccionEnvio FROM ped.Pedidos ORDER BY Fecha DESC", cn);
    await using var rd = await cmd.ExecuteReaderAsync();
    while (await rd.ReadAsync())
        pedidos.Add(LeerPedido(rd));

    return Results.Ok(pedidos);
});

app.Run();

// ------------------------------------------------------------------ utilidades
static int UsuarioId(ClaimsPrincipal user) =>
    int.Parse(user.FindFirstValue(ClaimTypes.NameIdentifier) ?? user.FindFirstValue("sub") ?? "0");

static Pedido LeerPedido(SqlDataReader rd) =>
    new(rd.GetInt32(0), rd.GetInt32(1), rd.GetDecimal(2), rd.GetString(3), rd.GetDateTime(4), rd.GetString(5));

record ItemCarrito(int ProductoId, int Cantidad, decimal PrecioUnitario);
record CrearPedido(List<ItemCarrito> Items, string DireccionEnvio, string NumeroTarjeta, string Cvv);
record Pedido(int Id, int UsuarioId, decimal Total, string Estado, DateTime Fecha, string DireccionEnvio);
record ItemPedido(int ProductoId, int Cantidad, decimal PrecioUnitario);
record PedidoConItems(Pedido Pedido, List<ItemPedido> Items);
