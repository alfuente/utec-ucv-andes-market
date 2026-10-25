using Microsoft.AspNetCore.Mvc;
using Web.Models;

namespace Web.Controllers;

public class CuentaController : ControladorBase
{
    public CuentaController(IHttpClientFactory http) : base(http) { }

    [HttpGet]
    public IActionResult Login(string? returnUrl)
    {
        ViewBag.ReturnUrl = returnUrl;
        return View();
    }

    [HttpPost]
    public async Task<IActionResult> Login(string email, string password, string? returnUrl)
    {
        var resp = await Api().PostAsJsonAsync("/api/identity/login", new { email, password });
        if (!resp.IsSuccessStatusCode)
        {
            ViewBag.Error = "Usuario o clave incorrectos";
            ViewBag.ReturnUrl = returnUrl;
            return View();
        }

        var login = await resp.Content.ReadFromJsonAsync<RespuestaLogin>();
        var opciones = new CookieOptions { Expires = DateTimeOffset.UtcNow.AddDays(30) };
        Response.Cookies.Append("token", login!.Token, opciones);
        Response.Cookies.Append("rol", login.Rol, opciones);
        Response.Cookies.Append("nombre", login.Nombre, opciones);

        if (!string.IsNullOrEmpty(returnUrl))
            return Redirect(returnUrl);

        return RedirectToAction("Index", "Home");
    }

    public IActionResult Salir()
    {
        Response.Cookies.Delete("token");
        Response.Cookies.Delete("rol");
        Response.Cookies.Delete("nombre");
        return RedirectToAction("Index", "Home");
    }
}
