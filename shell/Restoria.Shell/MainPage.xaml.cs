using Microsoft.Phone.Controls;
using Restoria.Bridge;
using System.Windows;

namespace Restoria.Shell
{
    public partial class MainPage : PhoneApplicationPage
    {
        public MainPage()
        {
            InitializeComponent();
            Loaded += MainPage_Loaded;
        }

        private void MainPage_Loaded(object sender, RoutedEventArgs e)
        {
            LocalStore.Set("shell", "ok");
            var stored = LocalStore.Get("shell");
            StatusText.Text = stored == "ok"
                ? "shell ok  bridge " + BridgeInfo.Version
                : "store failed";
        }
    }
}
