import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

void main() => runApp(const WeatherApp());

class WeatherApp extends StatelessWidget {
  const WeatherApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Weather App',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: Colors.blue,
        brightness: Brightness.dark,
        useMaterial3: true,
      ),
      home: const WeatherScreen(),
    );
  }
}

class Weather {
  final String city;
  final String country;
  final double temp;
  final double feelsLike;
  final int humidity;
  final double wind;
  final int code;
  final List<DayForecast> days;

  Weather({
    required this.city,
    required this.country,
    required this.temp,
    required this.feelsLike,
    required this.humidity,
    required this.wind,
    required this.code,
    required this.days,
  });
}

class DayForecast {
  final DateTime date;
  final int code;
  final double max;
  final double min;

  DayForecast(this.date, this.code, this.max, this.min);
}

class WeatherService {
  static Future<Map<String, dynamic>> _getJson(Uri url) async {
    final res = await http.get(url).timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) {
      throw Exception('Server error: ${res.statusCode}');
    }
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  static Future<Weather> fetch(String cityName) async {
    // Step 1: city name se latitude/longitude
    final geo = await _getJson(Uri.https(
      'geocoding-api.open-meteo.com',
      '/v1/search',
      {'name': cityName, 'count': '1'},
    ));

    final results = geo['results'] as List?;
    if (results == null || results.isEmpty) {
      throw Exception('City nahi mili');
    }
    final place = results.first;

    // Step 2: weather data
    final data = await _getJson(Uri.https(
      'api.open-meteo.com',
      '/v1/forecast',
      {
        'latitude': '${place['latitude']}',
        'longitude': '${place['longitude']}',
        'current':
        'temperature_2m,relative_humidity_2m,apparent_temperature,weather_code,wind_speed_10m',
        'daily': 'weather_code,temperature_2m_max,temperature_2m_min',
        'timezone': 'auto',
      },
    ));

    final current = data['current'];
    final daily = data['daily'];

    final days = List.generate(
      (daily['time'] as List).length,
          (i) => DayForecast(
        DateTime.parse(daily['time'][i]),
        (daily['weather_code'][i] as num).toInt(),
        (daily['temperature_2m_max'][i] as num).toDouble(),
        (daily['temperature_2m_min'][i] as num).toDouble(),
      ),
    );

    return Weather(
      city: place['name'],
      country: place['country'] ?? '',
      temp: (current['temperature_2m'] as num).toDouble(),
      feelsLike: (current['apparent_temperature'] as num).toDouble(),
      humidity: (current['relative_humidity_2m'] as num).toInt(),
      wind: (current['wind_speed_10m'] as num).toDouble(),
      code: (current['weather_code'] as num).toInt(),
      days: days,
    );
  }
}

// Weather code ko text aur icon mein badalna
(String, IconData) describe(int code) {
  if (code == 0) return ('Clear Sky', Icons.wb_sunny);
  if (code <= 3) return ('Cloudy', Icons.cloud);
  if (code <= 48) return ('Fog', Icons.foggy);
  if (code <= 67) return ('Rain', Icons.water_drop);
  if (code <= 77) return ('Snow', Icons.ac_unit);
  if (code <= 82) return ('Rain Showers', Icons.umbrella);
  if (code <= 86) return ('Snow Showers', Icons.ac_unit);
  return ('Thunderstorm', Icons.thunderstorm);
}

class WeatherScreen extends StatefulWidget {
  const WeatherScreen({super.key});

  @override
  State<WeatherScreen> createState() => _WeatherScreenState();
}

class _WeatherScreenState extends State<WeatherScreen> {
  final _controller = TextEditingController();
  String _city = 'Lahore';
  late Future<Weather> _future;

  @override
  void initState() {
    super.initState();
    _future = WeatherService.fetch(_city);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _search() {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _city = text;
      _future = WeatherService.fetch(_city);
    });
  }

  Future<void> _refresh() async {
    final next = WeatherService.fetch(_city);
    setState(() {
      _future = next;
    });
    try {
      await next;
    } catch (_) {
      // Error FutureBuilder screen par dikhata hai
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Weather App'), centerTitle: true),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: TextField(
                controller: _controller,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _search(),
                decoration: InputDecoration(
                  hintText: 'City ka naam likhein',
                  filled: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.search),
                    onPressed: _search,
                  ),
                ),
              ),
            ),
            Expanded(
              child: FutureBuilder<Weather>(
                future: _future,
                builder: (context, snap) {
                  if (snap.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snap.hasError) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.error_outline, size: 48),
                            const SizedBox(height: 12),
                            Text('${snap.error}', textAlign: TextAlign.center),
                            const SizedBox(height: 12),
                            FilledButton(
                              onPressed: _refresh,
                              child: const Text('Dobara koshish karein'),
                            ),
                          ],
                        ),
                      ),
                    );
                  }
                  return RefreshIndicator(
                    onRefresh: _refresh,
                    child: WeatherView(weather: snap.data!),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class WeatherView extends StatelessWidget {
  final Weather weather;

  const WeatherView({super.key, required this.weather});

  @override
  Widget build(BuildContext context) {
    final (label, icon) = describe(weather.code);
    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          '${weather.city}, ${weather.country}',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 16),
        Icon(icon, size: 100, color: Colors.amber),
        Text(
          '${weather.temp.round()}°C',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 72, fontWeight: FontWeight.w300),
        ),
        Text(label,
            textAlign: TextAlign.center, style: const TextStyle(fontSize: 20)),
        const SizedBox(height: 24),
        Row(
          children: [
            _info(Icons.thermostat, 'Feels Like',
                '${weather.feelsLike.round()}°C'),
            _info(Icons.water_drop, 'Humidity', '${weather.humidity}%'),
            _info(Icons.air, 'Wind', '${weather.wind.round()} km/h'),
          ],
        ),
        const SizedBox(height: 24),
        const Text('7 Day Forecast', style: TextStyle(fontSize: 18)),
        const SizedBox(height: 8),
        for (final d in weather.days)
          Card(
            child: ListTile(
              leading: Icon(describe(d.code).$2),
              title: Text(
                  '${weekdays[d.date.weekday - 1]}  ${d.date.day}/${d.date.month}'),
              subtitle: Text(describe(d.code).$1),
              trailing: Text('${d.max.round()}° / ${d.min.round()}°'),
            ),
          ),
      ],
    );
  }

  Widget _info(IconData icon, String title, String value) {
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            children: [
              Icon(icon),
              const SizedBox(height: 8),
              Text(title, style: const TextStyle(fontSize: 12)),
              Text(value, style: const TextStyle(fontWeight: FontWeight.bold)),
            ],
          ),
        ),
      ),
    );
  }
}