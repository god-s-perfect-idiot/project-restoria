using System;
using System.Net;
using System.Text;
using System.Threading.Tasks;

namespace Restoria.Bridge
{
    public static class Http
    {
        const string UserAgent = "Restoria/1 (Windows Phone 8.1)";

        public static Task<string> GetStringAsync(string url)
        {
            if (string.IsNullOrWhiteSpace(url))
            {
                throw new ArgumentException("url");
            }

            var client = Create();
            var tcs = new TaskCompletionSource<string>();
            client.DownloadStringCompleted += (sender, e) => Finish(tcs, e.Error, e.Cancelled, e.Result);
            client.DownloadStringAsync(new Uri(url));
            return tcs.Task;
        }

        public static Task<string> PostStringAsync(string url, string body, string contentType)
        {
            if (string.IsNullOrWhiteSpace(url))
            {
                throw new ArgumentException("url");
            }

            var client = Create();
            if (!string.IsNullOrEmpty(contentType))
            {
                client.Headers[HttpRequestHeader.ContentType] = contentType;
            }

            var tcs = new TaskCompletionSource<string>();
            client.UploadStringCompleted += (sender, e) => Finish(tcs, e.Error, e.Cancelled, e.Result);
            client.UploadStringAsync(new Uri(url), body ?? "");
            return tcs.Task;
        }

        static WebClient Create()
        {
            var client = new WebClient();
            client.Encoding = Encoding.UTF8;
            client.Headers[HttpRequestHeader.UserAgent] = UserAgent;
            return client;
        }

        static void Finish(TaskCompletionSource<string> tcs, Exception error, bool cancelled, string result)
        {
            if (error != null)
            {
                tcs.TrySetException(error);
            }
            else if (cancelled)
            {
                tcs.TrySetCanceled();
            }
            else
            {
                tcs.TrySetResult(result);
            }
        }
    }
}
