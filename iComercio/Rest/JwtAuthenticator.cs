using System;
using System.Collections.Generic;
using System.Linq;
using Newtonsoft.Json;
using RestSharp;

namespace iComercio.Rest
{
    /// <summary>
    /// Autenticacion contra iFinan.Api: pide el token en api/auth/token, lo reutiliza
    /// mientras este vigente y lo envia como Bearer.
    /// </summary>
    internal class JwtAuthenticator : IAuthenticator
    {
        private class Sesion
        {
            public string Token { get; set; }
            public DateTime ExpiresAt { get; set; }
        }

        private static readonly log4net.ILog log = log4net.LogManager.GetLogger(System.Reflection.MethodBase.GetCurrentMethod().DeclaringType);
        private static readonly object candado = new object();
        private static readonly Dictionary<string, Sesion> sesiones = new Dictionary<string, Sesion>();

        private readonly string usuario;
        private readonly string clave;

        public JwtAuthenticator(string usuario, string clave)
        {
            this.usuario = usuario;
            this.clave = clave;
        }

        public void Authenticate(IRestClient client, IRestRequest request)
        {
            string token = ObtenerToken(client.BaseUrl.ToString());
            if (token != null && !request.Parameters.Any(p => p.Name == "Authorization"))
                request.AddHeader("Authorization", "Bearer " + token);
        }

        /// <summary>Descarta los tokens guardados (por ejemplo despues de un 401).</summary>
        public static void Olvidar()
        {
            lock (candado)
                sesiones.Clear();
        }

        private string ObtenerToken(string baseUrl)
        {
            string llave = baseUrl + "|" + usuario;
            lock (candado)
            {
                Sesion sesion;
                if (sesiones.TryGetValue(llave, out sesion) && sesion.ExpiresAt.ToUniversalTime() > DateTime.UtcNow.AddMinutes(5))
                    return sesion.Token;

                var login = new RestRequest("api/auth/token", Method.POST);
                login.RequestFormat = DataFormat.Json;
                login.AddBody(new { Username = usuario, Password = clave });

                IRestResponse respuesta = new RestClient(baseUrl).Execute(login);
                if ((int)respuesta.StatusCode != 200)
                {
                    log.Error("No se pudo obtener el token en " + baseUrl + " para el usuario " + usuario
                              + ": Status " + (int)respuesta.StatusCode + " " + respuesta.ErrorMessage);
                    return null;
                }

                sesion = JsonConvert.DeserializeObject<Sesion>(respuesta.Content);
                sesiones[llave] = sesion;
                return sesion.Token;
            }
        }
    }
}
