using Microsoft.Data.SqlClient;

namespace AgileGatekeeper.Services.Database;

/// <summary>
/// Traduce excepciones de SQL Server a mensajes legibles para la UI.
/// Los errores de negocio lanzados con THROW (número &gt;= 50000) se muestran tal cual;
/// el resto se oculta tras un mensaje genérico para no filtrar detalles internos.
/// </summary>
public static class SqlErrorTranslator
{
    private const int BusinessErrorThreshold = 50000;

    public static string Translate(Exception exception, string fallbackMessage)
    {
        if (exception is SqlException sqlException && sqlException.Number >= BusinessErrorThreshold)
        {
            return sqlException.Message;
        }

        return fallbackMessage;
    }
}
