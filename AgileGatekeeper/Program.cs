using AgileGatekeeper.Components;
using AgileGatekeeper.Models.Auth;
using AgileGatekeeper.Services.Auth;
using AgileGatekeeper.Services.Database;
using AgileGatekeeper.Services.Notifications;
using AgileGatekeeper.Services.Security;
using AgileGatekeeper.Services.Solicitudes;
using AgileGatekeeper.Services.Theme;

var builder = WebApplication.CreateBuilder(args);

// Add services to the container.
builder.Services.AddRazorComponents()
    .AddInteractiveServerComponents();

// Strongly-typed options from appsettings.json
builder.Services.Configure<JwtSettings>(builder.Configuration.GetSection("Jwt"));
builder.Services.Configure<AuthenticationConfig>(builder.Configuration.GetSection("Authentication"));

// Register Database, Security & Application Services (Dapper & JWT)
builder.Services.AddSingleton<IDbConnectionFactory, DbConnectionFactory>();
builder.Services.AddSingleton<IJwtTokenService, JwtTokenService>();
builder.Services.AddScoped<IAuthService, AuthService>();
builder.Services.AddScoped<IThemeService, ThemeService>();

// Seguridad: menú dinámico por rol y administración de roles (configuración en BD)
builder.Services.AddScoped<IMenuService, MenuService>();
builder.Services.AddScoped<IRoleService, RoleService>();

// Módulo de Solicitudes, SLA de Triaje y Notificaciones
builder.Services.AddScoped<IRequirementService, RequirementService>();
builder.Services.AddScoped<INotificationService, NotificationService>();
builder.Services.AddHostedService<SlaMonitorHostedService>();

var app = builder.Build();

// Configure the HTTP request pipeline.
if (!app.Environment.IsDevelopment())
{
    app.UseExceptionHandler("/Error", createScopeForErrors: true);
}
app.UseStatusCodePagesWithReExecute("/not-found", createScopeForStatusCodePages: true);
app.UseAntiforgery();

app.MapStaticAssets();
app.MapRazorComponents<App>()
    .AddInteractiveServerRenderMode();

app.Run();
