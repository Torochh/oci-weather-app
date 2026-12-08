import 'dart:convert';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('pl_PL', null);
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Meteo Wykresy',
      theme: ThemeData.dark(),
      home: const WeatherScreen(),
    );
  }
}

/// Configure at build/run time via:
/// flutter run --dart-define=WEATHER_API_URL=http://<OCI_HOST>:8000/weather
const String backendBaseUrl = String.fromEnvironment(
  'WEATHER_API_URL',
  defaultValue: 'http://YOUR_OCI_SERVER_IP:8000/weather',
);

class WeatherScreen extends StatefulWidget {
  const WeatherScreen({super.key});

  @override
  State<WeatherScreen> createState() => _WeatherScreenState();
}

class _WeatherScreenState extends State<WeatherScreen> {
  Map<String, dynamic>? weatherData;
  bool isLoading = true;
  String errorMsg = "";
  String cityName = "Ładowanie lokalizacji...";

  @override
  void initState() {
    super.initState();
    getLocationAndWeather();
  }

  Future<void> getLocationAndWeather() async {
    setState(() {
      isLoading = true;
      errorMsg = "";
    });
    try {
      final Position? position = await _determinePosition();

      double lat = 52.2297;
      double lon = 21.0122;

      if (position != null) {
        lat = position.latitude;
        lon = position.longitude;
        try {
          await fetchCityName(lat, lon);
        } catch (_) {
          setState(() => cityName = "Moja lokalizacja");
        }
      } else {
        setState(() => cityName = "Warszawa (Domyślna)");
      }

      await fetchWeatherData(lat, lon);
    } catch (e) {
      setState(() {
        errorMsg = "Wystąpił błąd: $e";
        isLoading = false;
      });
    }
  }

  Future<Position?> _determinePosition() async {
    final bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      return Geolocator.getLastKnownPosition();
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        return null;
      }
    }

    if (permission == LocationPermission.deniedForever) {
      return null;
    }

    try {
      return await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.low,
        timeLimit: const Duration(seconds: 5),
      );
    } catch (_) {
      return Geolocator.getLastKnownPosition();
    }
  }

  Future<void> fetchCityName(double lat, double lon) async {
    try {
      final url = Uri.parse(
        "https://nominatim.openstreetmap.org/reverse?format=json&lat=$lat&lon=$lon&zoom=10",
      );
      final response = await http.get(
        url,
        headers: {'User-Agent': 'MeteoWykresyApp/1.0'},
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['address'] != null) {
          final String? city = data['address']['city'] ??
              data['address']['town'] ??
              data['address']['village'] ??
              data['address']['suburb'];
          if (city != null && city.isNotEmpty) {
            setState(() => cityName = city);
            return;
          }
        }
      }
    } catch (_) {}

    try {
      final openMeteoGeoUrl = Uri.parse(
        "https://geocoding-api.open-meteo.com/v1/reverse?latitude=$lat&longitude=$lon&count=1&language=pl",
      );
      final response = await http.get(openMeteoGeoUrl);

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['results'] != null && data['results'].isNotEmpty) {
          final String? city = data['results'][0]['name'];
          if (city != null && city.isNotEmpty) {
            setState(() => cityName = city);
            return;
          }
        }
      }
    } catch (_) {}

    setState(() => cityName = "Aktualna lokalizacja");
  }

  Future<void> fetchWeatherData(double lat, double lon) async {
    try {
      final response = await http.get(
        Uri.parse("$backendBaseUrl?lat=$lat&lon=$lon"),
      );
      if (response.statusCode == 200) {
        setState(() {
          weatherData = json.decode(response.body);
          isLoading = false;
        });
      } else {
        setState(() {
          errorMsg = "Błąd serwera: ${response.statusCode}";
          isLoading = false;
        });
      }
    } catch (_) {
      setState(() {
        errorMsg = "Nie można połączyć się z serwerem API";
        isLoading = false;
      });
    }
  }

  int _findCurrentHourIndex() {
    if (weatherData == null) return 0;
    try {
      final List<dynamic> times = weatherData!['hourly']['time'];
      final now = DateTime.now();
      for (int i = 0; i < times.length; i++) {
        final DateTime hourlyTime = DateTime.parse(times[i]);
        if (hourlyTime.year == now.year &&
            hourlyTime.month == now.month &&
            hourlyTime.day == now.day &&
            hourlyTime.hour == now.hour) {
          return i;
        }
      }
    } catch (_) {}
    return 0;
  }

  String getWeatherDescription(int code) {
    if (code == 0) return "Czyste niebo";
    if (code <= 3) return "Zachmurzenie";
    if (code <= 48) return "Mgła";
    if (code <= 55) return "Mżawka";
    if (code <= 65) return "Deszcz";
    if (code <= 75) return "Śnieg";
    if (code <= 82) return "Ulewa";
    return "Burza";
  }

  IconData getWeatherIcon(int code) {
    if (code == 0) return Icons.wb_sunny;
    if (code <= 3) return Icons.cloud_queue;
    if (code <= 48) return Icons.dehaze;
    if (code <= 55) return Icons.grain;
    if (code <= 65) return Icons.umbrella;
    if (code <= 75) return Icons.ac_unit;
    if (code <= 82) return Icons.beach_access;
    return Icons.thunderstorm;
  }

  String getWeatherBackgroundImage(int code, double temp, double wind) {
    if (temp >= 30) return 'assets/upal.jpg';
    if (temp <= -5) return 'assets/bardzozmino.jpg';
    if (wind >= 25) return 'assets/wiatr.jpg';

    if (code == 0) return 'assets/slonce.jpg';
    if (code <= 3) return 'assets/sloncezchmurami.jpg';
    if (code <= 48) return 'assets/chmury.jpg';
    if (code <= 55 || code <= 65 || code <= 82) return 'assets/deszcz.jpg';
    if (code <= 75) return 'assets/snieg.jpg';
    return 'assets/burza.jpg';
  }

  Map<String, dynamic> getDailySummary(int dayIndex) {
    if (weatherData == null) return {"temp": 0.0, "code": 0, "date": ""};
    final int startIndex = dayIndex * 24;
    double sum = 0;
    for (int i = startIndex; i < startIndex + 24; i++) {
      sum += (weatherData!['hourly']['temperature_2m'][i] as num).toDouble();
    }
    final double avgTemp = sum / 24;
    final int dailyCode = weatherData!['hourly']['weather_code'][startIndex + 12];
    final String rawTime = weatherData!['hourly']['time'][startIndex];
    final DateTime dateTime = DateTime.parse(rawTime);
    String dayName = DateFormat('EEEE', 'pl_PL').format(dateTime);
    dayName = dayName[0].toUpperCase() + dayName.substring(1);

    return {"temp": avgTemp, "code": dailyCode, "date": dayName};
  }

  LineChartData getCustomChartData({
    required List<LineChartBarData> lines,
    required String unit,
    double? minY,
    double? maxY,
  }) {
    return LineChartData(
      minY: minY,
      maxY: maxY,
      lineTouchData: LineTouchData(
        handleBuiltInTouches: true,
        touchTooltipData: LineTouchTooltipData(
          getTooltipColor: (touchedSpot) => Colors.blueGrey[900]!,
          tooltipMargin: 8,
          getTooltipItems: (List<LineBarSpot> touchedSpots) {
            return touchedSpots.map((barSpot) {
              final rawTime = weatherData!['hourly']['time'][barSpot.x.toInt()];
              final DateTime dateTime = DateTime.parse(rawTime);
              final String timeStr =
                  DateFormat('EEEE HH:mm', 'pl_PL').format(dateTime);
              return LineTooltipItem(
                '$timeStr\n${barSpot.y.toStringAsFixed(1)} $unit',
                const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              );
            }).toList();
          },
        ),
      ),
      gridData: const FlGridData(
        show: true,
        drawVerticalLine: true,
        checkToShowVerticalLine: _checkVerticalGrid,
      ),
      titlesData: FlTitlesData(
        topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        bottomTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            interval: 12,
            getTitlesWidget: (value, meta) {
              if (weatherData == null) return const Text('');
              final index = value.toInt();
              if (index < 0 || index >= 72) return const Text('');
              final rawTime = weatherData!['hourly']['time'][index];
              final DateTime dateTime = DateTime.parse(rawTime);
              return Padding(
                padding: const EdgeInsets.only(top: 8.0),
                child: Text(
                  DateFormat('E HH:mm', 'pl_PL').format(dateTime),
                  style: const TextStyle(fontSize: 10, color: Colors.grey),
                ),
              );
            },
          ),
        ),
        leftTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 40,
            getTitlesWidget: (value, meta) => Text(
              '${value.toStringAsFixed(1)}$unit',
              style: const TextStyle(fontSize: 10, color: Colors.grey),
            ),
          ),
        ),
      ),
      borderData: FlBorderData(
        show: true,
        border: Border.all(color: Colors.white24),
      ),
      lineBarsData: lines,
    );
  }

  static bool _checkVerticalGrid(double value) => value % 12 == 0;

  @override
  Widget build(BuildContext context) {
    final int currentIndex = _findCurrentHourIndex();
    final int currentCode = weatherData != null
        ? weatherData!['hourly']['weather_code'][currentIndex]
        : 0;
    final double currentTemp = weatherData != null
        ? (weatherData!['hourly']['temperature_2m'][currentIndex] as num)
            .toDouble()
        : 0.0;
    final double currentWind = weatherData != null
        ? (weatherData!['hourly']['wind_speed_10m'][currentIndex] as num)
            .toDouble()
        : 0.0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Meteogramy szczegółowe'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: getLocationAndWeather,
          ),
        ],
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : errorMsg.isNotEmpty
              ? Center(
                  child: Text(
                    errorMsg,
                    style: const TextStyle(color: Colors.red),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: getLocationAndWeather,
                  child: ListView(
                    padding: const EdgeInsets.all(16.0),
                    children: [
                      Card(
                        clipBehavior: Clip.antiAlias,
                        elevation: 6,
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: Container(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [
                                      Colors.blueGrey.shade900,
                                      Colors.indigo.shade900,
                                    ],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                ),
                              ),
                            ),
                            Positioned.fill(
                              child: ColorFiltered(
                                colorFilter: ColorFilter.mode(
                                  Colors.black.withOpacity(0.45),
                                  BlendMode.darken,
                                ),
                                child: Image.asset(
                                  getWeatherBackgroundImage(
                                    currentCode,
                                    currentTemp,
                                    currentWind,
                                  ),
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) =>
                                      const SizedBox.shrink(),
                                ),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.all(20.0),
                              child: Column(
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      const Icon(
                                        Icons.location_on,
                                        color: Colors.redAccent,
                                        size: 22,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        cityName,
                                        style: const TextStyle(
                                          fontSize: 22,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.white,
                                          letterSpacing: 1.2,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    "$currentTemp°C",
                                    style: const TextStyle(
                                      fontSize: 52,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    getWeatherDescription(currentCode),
                                    style: const TextStyle(
                                      fontSize: 22,
                                      color: Colors.white70,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  const SizedBox(height: 24),
                                  Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withOpacity(0.25),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceAround,
                                      children: [
                                        Column(
                                          children: [
                                            const Icon(
                                              Icons.air,
                                              color: Colors.greenAccent,
                                            ),
                                            Text(
                                              "$currentWind km/h",
                                              style: const TextStyle(
                                                color: Colors.white,
                                              ),
                                            ),
                                            const Text(
                                              "Wiatr",
                                              style: TextStyle(
                                                color: Colors.white60,
                                                fontSize: 11,
                                              ),
                                            ),
                                          ],
                                        ),
                                        Column(
                                          children: [
                                            const Icon(
                                              Icons.compress,
                                              color: Colors.orangeAccent,
                                            ),
                                            Text(
                                              "${weatherData!['hourly']['surface_pressure'][currentIndex]} hPa",
                                              style: const TextStyle(
                                                color: Colors.white,
                                              ),
                                            ),
                                            const Text(
                                              "Ciśnienie",
                                              style: TextStyle(
                                                color: Colors.white60,
                                                fontSize: 11,
                                              ),
                                            ),
                                          ],
                                        ),
                                        Column(
                                          children: [
                                            const Icon(
                                              Icons.cloud,
                                              color: Colors.lightBlueAccent,
                                            ),
                                            Text(
                                              "${weatherData!['hourly']['cloud_cover'][currentIndex]}%",
                                              style: const TextStyle(
                                                color: Colors.white,
                                              ),
                                            ),
                                            const Text(
                                              "Chmury",
                                              style: TextStyle(
                                                color: Colors.white60,
                                                fontSize: 11,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      Card(
                        color: Colors.blueGrey[900]!.withOpacity(0.5),
                        elevation: 2,
                        child: Padding(
                          padding: const EdgeInsets.all(12.0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: List.generate(3, (index) {
                              final summary = getDailySummary(index);
                              return Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 8.0),
                                child: Row(
                                  children: [
                                    Expanded(
                                      flex: 3,
                                      child: Text(
                                        summary['date'],
                                        style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      flex: 4,
                                      child: Row(
                                        children: [
                                          Icon(
                                            getWeatherIcon(summary['code']),
                                            color: Colors.blueAccent,
                                            size: 20,
                                          ),
                                          const SizedBox(width: 8),
                                          Text(
                                            getWeatherDescription(
                                              summary['code'],
                                            ),
                                            style: const TextStyle(
                                              color: Colors.grey,
                                              fontSize: 14,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Text(
                                      "śr. ${summary['temp'].toStringAsFixed(1)}°C",
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.orangeAccent,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }),
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      const Text(
                        "METEOGRAMY (PROGNOZA GODZINOWA)",
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.blueAccent,
                        ),
                      ),
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          buildLegendIndicator(Colors.orange, "Temperatura"),
                          const SizedBox(width: 16),
                          buildLegendIndicator(
                            Colors.redAccent.withOpacity(0.7),
                            "Odczuwalna",
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 180,
                        child: LineChart(
                          getCustomChartData(
                            unit: "°C",
                            lines: [
                              LineChartBarData(
                                spots: List.generate(
                                  72,
                                  (i) => FlSpot(
                                    i.toDouble(),
                                    (weatherData!['hourly']['temperature_2m'][i]
                                            as num)
                                        .toDouble(),
                                  ),
                                ),
                                isCurved: true,
                                color: Colors.orange,
                                barWidth: 3,
                                dotData: const FlDotData(show: false),
                              ),
                              LineChartBarData(
                                spots: List.generate(
                                  72,
                                  (i) => FlSpot(
                                    i.toDouble(),
                                    (weatherData!['hourly']
                                            ['apparent_temperature'][i] as num)
                                        .toDouble(),
                                  ),
                                ),
                                isCurved: true,
                                color: Colors.redAccent.withOpacity(0.5),
                                barWidth: 2,
                                dotData: const FlDotData(show: false),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      Row(
                        children: [
                          buildLegendIndicator(Colors.blueAccent, "Opady"),
                        ],
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 180,
                        child: LineChart(
                          getCustomChartData(
                            unit: "mm",
                            lines: [
                              LineChartBarData(
                                spots: List.generate(
                                  72,
                                  (i) => FlSpot(
                                    i.toDouble(),
                                    (weatherData!['hourly']['precipitation'][i]
                                            as num)
                                        .toDouble(),
                                  ),
                                ),
                                isCurved: false,
                                color: Colors.blueAccent,
                                barWidth: 2,
                                belowBarData: BarAreaData(
                                  show: true,
                                  color: Colors.blue.withOpacity(0.3),
                                ),
                                dotData: const FlDotData(show: false),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      Row(
                        children: [
                          buildLegendIndicator(Colors.white70, "Zachmurzenie"),
                        ],
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 180,
                        child: LineChart(
                          getCustomChartData(
                            unit: "%",
                            minY: 0,
                            maxY: 100,
                            lines: [
                              LineChartBarData(
                                spots: List.generate(
                                  72,
                                  (i) => FlSpot(
                                    i.toDouble(),
                                    (weatherData!['hourly']['cloud_cover'][i]
                                            as num)
                                        .toDouble(),
                                  ),
                                ),
                                isCurved: true,
                                color: Colors.white70,
                                barWidth: 1.5,
                                belowBarData: BarAreaData(
                                  show: true,
                                  color: Colors.grey.withOpacity(0.15),
                                ),
                                dotData: const FlDotData(show: false),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      Row(
                        children: [
                          buildLegendIndicator(Colors.greenAccent, "Wiatr"),
                          const SizedBox(width: 16),
                          buildLegendIndicator(
                            Colors.teal.withOpacity(0.7),
                            "Porywy",
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 180,
                        child: LineChart(
                          getCustomChartData(
                            unit: "km/h",
                            lines: [
                              LineChartBarData(
                                spots: List.generate(
                                  72,
                                  (i) => FlSpot(
                                    i.toDouble(),
                                    (weatherData!['hourly']['wind_speed_10m'][i]
                                            as num)
                                        .toDouble(),
                                  ),
                                ),
                                isCurved: true,
                                color: Colors.greenAccent,
                                barWidth: 2.5,
                                dotData: const FlDotData(show: false),
                              ),
                              LineChartBarData(
                                spots: List.generate(
                                  72,
                                  (i) => FlSpot(
                                    i.toDouble(),
                                    (weatherData!['hourly']['wind_gusts_10m'][i]
                                            as num)
                                        .toDouble(),
                                  ),
                                ),
                                isCurved: true,
                                color: Colors.teal.withOpacity(0.5),
                                barWidth: 1.5,
                                dotData: const FlDotData(show: false),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      Row(
                        children: [
                          buildLegendIndicator(Colors.purpleAccent, "Ciśnienie"),
                        ],
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 180,
                        child: LineChart(
                          getCustomChartData(
                            unit: "hPa",
                            lines: [
                              LineChartBarData(
                                spots: List.generate(
                                  72,
                                  (i) => FlSpot(
                                    i.toDouble(),
                                    (weatherData!['hourly']['surface_pressure']
                                            [i] as num)
                                        .toDouble(),
                                  ),
                                ),
                                isCurved: true,
                                color: Colors.purpleAccent,
                                barWidth: 2,
                                dotData: const FlDotData(show: false),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 40),
                    ],
                  ),
                ),
    );
  }

  Widget buildLegendIndicator(Color color, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          text,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}
