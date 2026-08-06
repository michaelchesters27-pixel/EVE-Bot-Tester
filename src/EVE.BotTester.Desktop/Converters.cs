using System.Globalization;
using System.Windows.Data;
using EVE.BotTester.Domain;

namespace EVE.BotTester.Desktop;

public sealed class DecimalFormatConverter : IValueConverter
{
    public object Convert(object value, Type targetType, object parameter, CultureInfo culture) => value switch
    {
        decimal number when parameter as string == "percent" => $"{number:N2}%",
        decimal number => $"{number:N2}",
        _ => "—"
    };
    public object ConvertBack(object value, Type targetType, object parameter, CultureInfo culture) => throw new NotSupportedException();
}

public sealed class EnumRadioConverter : IValueConverter
{
    public object Convert(object value, Type targetType, object parameter, CultureInfo culture) =>
        value is BacktestPeriod period && parameter is string name && period.ToString() == name;
    public object ConvertBack(object value, Type targetType, object parameter, CultureInfo culture) =>
        value is true && parameter is string name ? Enum.Parse<BacktestPeriod>(name) : Binding.DoNothing;
}
