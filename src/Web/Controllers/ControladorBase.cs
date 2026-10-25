using System.Net.Http.Headers;
using Microsoft.AspNetCore.Mvc;

namespace Web.Controllers;

public abstract class ControladorBase : Controller
{
    private readonly IHttpClientFactory _http;

    protected ControladorBase(IHttpClientFactory http) => _http = http;

    protected string? Token => Request.Cookies["token"];
    protected string? Rol => Request.Cookies["rol"];
    protected bool Autenticado => !string.IsNullOrEmpty(Token);

    /// <summary>Cliente HTTP hacia el api-gateway con el JWT del usuario.</summary>
    protected HttpClient Api()
    {
        var cliente = _http.CreateClient("api");
        if (Autenticado)
            cliente.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", Token);
        return cliente;
    }

    public override void OnActionExecuting(Microsoft.AspNetCore.Mvc.Filters.ActionExecutingContext context)
    {
        ViewBag.Usuario = Request.Cookies["nombre"];
        ViewBag.Rol = Rol;
        base.OnActionExecuting(context);
    }
}
