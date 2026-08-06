using System.Windows;
using System.Windows.Media;
using EVE.BotTester.Domain;

namespace EVE.BotTester.Desktop.Controls;

public sealed class CurveChart : FrameworkElement
{
    public static readonly DependencyProperty PointsProperty = DependencyProperty.Register(nameof(Points), typeof(IEnumerable<EquityPoint>), typeof(CurveChart), new FrameworkPropertyMetadata(null, FrameworkPropertyMetadataOptions.AffectsRender));
    public IEnumerable<EquityPoint>? Points { get => (IEnumerable<EquityPoint>?)GetValue(PointsProperty); set => SetValue(PointsProperty, value); }

    protected override void OnRender(DrawingContext context)
    {
        base.OnRender(context);
        context.DrawRoundedRectangle(new SolidColorBrush(Color.FromRgb(12, 18, 28)), new Pen(new SolidColorBrush(Color.FromRgb(37, 48, 68)), 1), new Rect(0, 0, ActualWidth, ActualHeight), 10, 10);
        var points = Points?.ToList() ?? [];
        if (points.Count < 2) return;
        var values = points.SelectMany(point => new[] { point.Balance, point.Equity }).ToArray();
        var min = values.Min(); var max = values.Max(); var range = Math.Max(1, max - min);
        DrawLine(context, points.Select((point, index) => Coordinate(index, point.Balance)), Color.FromRgb(45, 212, 191));
        DrawLine(context, points.Select((point, index) => Coordinate(index, point.Equity)), Color.FromRgb(139, 92, 246));
        return;

        Point Coordinate(int index, decimal value) => new(16 + index * Math.Max(1, ActualWidth - 32) / (points.Count - 1), 14 + (double)((max - value) / range) * Math.Max(1, ActualHeight - 28));
    }

    private static void DrawLine(DrawingContext context, IEnumerable<Point> points, Color color)
    {
        var geometry = new StreamGeometry();
        using (var drawing = geometry.Open())
        {
            var array = points.ToArray(); drawing.BeginFigure(array[0], false, false); drawing.PolyLineTo(array.Skip(1).ToArray(), true, false);
        }
        geometry.Freeze(); context.DrawGeometry(null, new Pen(new SolidColorBrush(color), 2), geometry);
    }
}
