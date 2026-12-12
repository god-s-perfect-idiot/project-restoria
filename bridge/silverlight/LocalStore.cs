using System;
using System.IO.IsolatedStorage;

namespace Restoria.Bridge
{
    public static class LocalStore
    {
        public static void Set(string key, string value)
        {
            if (string.IsNullOrEmpty(key))
            {
                throw new ArgumentException("key");
            }

            var settings = IsolatedStorageSettings.ApplicationSettings;
            settings[key] = value ?? "";
            settings.Save();
        }

        public static string Get(string key)
        {
            if (string.IsNullOrEmpty(key))
            {
                throw new ArgumentException("key");
            }

            object value;
            if (IsolatedStorageSettings.ApplicationSettings.TryGetValue(key, out value))
            {
                return value as string;
            }

            return null;
        }
    }
}
