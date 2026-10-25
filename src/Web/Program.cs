// -----------------------------------------------------------------------------
// web · Andes Market (ASP.NET Core MVC)
// Capa de presentación. Renderiza las páginas en el servidor y consume los
// microservicios a través del api-gateway. Guarda el JWT del usuario en una cookie.
// -----------------------------------------------------------------------------
var builder = WebApplication.CreateBuilder(args);

builder.Services.AddControllersWithViews();
builder.Services.AddHttpClient("api", c =>
    c.BaseAddress = new Uri(builder.Configuration["Api:BaseUrl"]!));

var app = builder.Build();

app.UseDeveloperExceptionPage();
app.UseStaticFiles();
app.UseRouting();

app.MapGet("/health", () => Results.Ok(new { estado = "ok", servicio = "web" }));
app.MapControllerRoute(name: "default", pattern: "{controller=Home}/{action=Index}/{id?}");

app.Run();
