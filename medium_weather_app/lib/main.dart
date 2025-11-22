import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';

void main() {
  runApp(const WeatherApp());
}

class WeatherApp extends StatefulWidget {
  const WeatherApp({super.key});

  @override
  State<WeatherApp> createState() => _WeatherAppState();
}

class _WeatherAppState extends State<WeatherApp>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _searchController = TextEditingController();

  String currentCityName = "";
  String currentRegion = "";
  String currentCountry = "";
  String? errorMessage;
  Map<String, dynamic>? weatherData;
  List<dynamic> suggestionList = [];
  bool isLoading = false; 

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  
  Future<void> _getLocation() async {
    _searchController.text = "";
    suggestionList.clear();

    setState(() {
      isLoading = true; 
      errorMessage = null;
      currentCityName = "Getting location..."; 
      currentRegion = "";
      currentCountry = "";
    });

    try {
      LocationPermission permission = await Geolocator.requestPermission();

      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        setState(() {
          isLoading = false;
          errorMessage =
              "Geolocation is not available, please enable it in your App settings.";
        });
        return;
      }

      Position pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );

      await _fetchWeatherByCoordinates(pos.latitude, pos.longitude, isGeolocation: true);
    } catch (e) {
      setState(() {
        isLoading = false;
        errorMessage = "Could not get location. Check device settings.";
      });
    }
  }

  
  Future<void> _searchSuggestions(String query) async {
    if (query.isEmpty) {
      setState(() => suggestionList = []);
      return;
    }

    if (isLoading) return; 

    final url =
        "https://geocoding-api.open-meteo.com/v1/search?name=$query&count=10";

    try {
      final response = await http.get(Uri.parse(url));
      if (response.statusCode != 200) return;

      final data = jsonDecode(response.body);
      if (data["results"] == null) return;

      setState(() {
        suggestionList = data["results"];
      });
    } catch (e) {
      
    }
  }

  
  Future<void> _fetchWeatherByCoordinates(double lat, double lon,
      {bool isGeolocation = false}) async {
    setState(() {
      isLoading = true;
      errorMessage = null;
      weatherData = null;
    });

    final url =
        "https://api.open-meteo.com/v1/forecast?latitude=$lat&longitude=$lon&current_weather=true&hourly=temperature_2m,weathercode,windspeed_10m&daily=weathercode,temperature_2m_max,temperature_2m_min&timezone=auto";

    try {
      final response = await http.get(Uri.parse(url));

      if (response.statusCode != 200) {
        setState(() => errorMessage = "The service connection is lost, please check your internet connection or try again later");
        return;
      }

      setState(() {
        weatherData = jsonDecode(response.body);
      });

      if (isGeolocation) {
        await _reverseGeocode(lat, lon); 
      }
    } catch (e) {
      setState(() => errorMessage = "API Error");
    } finally {
      setState(() => isLoading = false);
    }
  }

  
  Future<void> _searchCityWeather(String city) async {
    if (city.isEmpty) return;

    suggestionList.clear();
    setState(() {
      isLoading = true;
      errorMessage = null;
    });

    final geoUrl =
        "https://geocoding-api.open-meteo.com/v1/search?name=$city&count=1";

    try {
      final geoResponse = await http.get(Uri.parse(geoUrl));
      if (geoResponse.statusCode != 200) {
        setState(() => errorMessage = "Could not find any result for the supplied address or coordinates.");
        return;
      }

      final geoData = jsonDecode(geoResponse.body);
      if (geoData["results"] == null || geoData["results"].isEmpty) {
        setState(() => errorMessage = "Could not find any result for the supplied address or coordinates.");
        return;
      }

      final result = geoData["results"][0];

      String cityName = "";
      String region = "";
      String country = "";

      if (result.containsKey("name") && result["name"] != null) {
        cityName = result["name"];
      }
      if (result.containsKey("admin1") && result["admin1"] != null) {
        region = result["admin1"];
      }
      if (result.containsKey("country") && result["country"] != null) {
        country = result["country"];
      }

      setState(() {
        currentCityName = cityName;
        currentRegion = region;
        currentCountry = country;
        suggestionList = [];
        errorMessage = null;
      });

      _fetchWeatherByCoordinates(result["latitude"], result["longitude"]);
    } catch (e) {
      setState(() => errorMessage = "Connection error.");
    } finally {
      setState(() => isLoading = false);
    }
  }

  
  Future<void> _reverseGeocode(double lat, double lon) async {
    final url =
        "https://nominatim.openstreetmap.org/reverse?lat=$lat&lon=$lon&format=jsonv2";

    try {
      final response = await http.get(Uri.parse(url), headers: {
        "User-Agent": "WeatherAppFlutter", 
      });

      if (response.statusCode != 200) {
        throw Exception("Nominatim failed with status ${response.statusCode}");
      }

      final data = jsonDecode(response.body);

      if (data == null || data["address"] == null) {
        throw Exception("Nominatim returned no address data");
      }

      final address = data["address"];

      String city = address["city"] ?? address["town"] ?? address["village"] ?? address["suburb"] ?? "";
      String region = address["state"] ?? address["county"] ?? "";
      String country = address["country"] ?? "";


      setState(() {
        if (city.isNotEmpty) {
          currentCityName = city;
        } else {
          currentCityName = "$lat, $lon (Geo Error)";
        }
        currentRegion = region;
        currentCountry = country;
      });
    } catch (e) {
      setState(() {
        currentCityName = "$lat, $lon (Geo Error)";
        currentRegion = "";
        currentCountry = "";
      });
    }
  }


  String getWeatherDescription(int code) {
    switch (code) {
      case 0: return "Clear sky";
      case 1: return "Mainly clear";
      case 2: return "Partly cloudy";
      case 3: return "Overcast";
      case 45: return "Fog";
      case 48: return "Deposit rime fog";
      case 51: return "Light drizzle";
      case 53: return "Moderate drizzle";
      case 55: return "Dense drizzle";
      case 56: return "Light freezing drizzle";
      case 57: return "Dense freezing drizzle";
      case 61: return "Slight rain";
      case 63: return "Moderate rain";
      case 65: return "Heavy rain";
      case 66: return "Light freezing rain";
      case 67: return "Heavy freezing rain";
      case 71: return "Slight snow fall";
      case 73: return "Moderate snow fall";
      case 75: return "Heavy snow fall";
      case 77: return "Snow grains";
      case 80: return "Slight rain showers";
      case 81: return "Moderate rain showers";
      case 82: return "Violent rain showers";
      case 85: return "Slight snow showers";
      case 86: return "Heavy snow showers";
      case 95: return "Thunderstorm: Slight or moderate";
      case 96: return "Thunderstorm with slight hail";
      case 99: return "Thunderstorm with heavy hail";
      default: return "Unknown weather code ($code)";
    }
  }

  
  Widget _tabContent(String tabName, double fontSize) {
    if (errorMessage != null && errorMessage!.isNotEmpty) {
      return Center(
        child: Text(errorMessage!, style: const TextStyle(color: Colors.red, fontSize: 20)),
      );
    }
    
    if (isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (weatherData == null) {
      return Center(child: Text("Search a city or use geolocation.", style: TextStyle(fontSize: fontSize)));
    }

    Widget locationTitle = Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(currentCityName, style: TextStyle(fontSize: fontSize + 2, fontWeight: FontWeight.bold)),
        Text(currentRegion, style: TextStyle(fontSize: fontSize)),
        Text(currentCountry, style: TextStyle(fontSize: fontSize)),
        const SizedBox(height: 10),
      ],
    );

    if (tabName == "Currently") {
      final current = weatherData!["current_weather"];
      return Column(
        mainAxisAlignment: MainAxisAlignment.start,
        children: [
          locationTitle,
          Text("Temperature: ${current["temperature"]}°C", style: TextStyle(fontSize: fontSize)),
          Text("Weather: ${getWeatherDescription(current["weathercode"])}", style: TextStyle(fontSize: fontSize)),
          Text("Wind: ${current["windspeed"]} km/h", style: TextStyle(fontSize: fontSize)),
        ],
      );
    }

    if (tabName == "Today") {
      final hourly = weatherData!["hourly"];
      return Column(
        children: [
          locationTitle,
          Expanded(
            child: ListView.builder(
              itemCount: hourly["time"].length,
              itemBuilder: (context, index) {
                String timeStr = hourly["time"][index];
                String displayTime;
                
                try {
                  displayTime = timeStr.substring(11, 16); 
                } catch (e) {
                  displayTime = timeStr; 
                }

                return Padding(
                  padding: const EdgeInsets.all(6),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      Expanded(child: Text(displayTime, textAlign: TextAlign.center)),
                      Expanded(child: Text("${hourly["temperature_2m"][index]}°C", textAlign: TextAlign.center)),
                      Expanded(child: Text(getWeatherDescription(hourly["weathercode"][index]), textAlign: TextAlign.center)),
                      Expanded(child: Text("${hourly["windspeed_10m"][index]} km/h", textAlign: TextAlign.center)),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      );
    }

    if (tabName == "Weekly") {
      final daily = weatherData!["daily"];
      return Column(
        children: [
          locationTitle,
          Expanded(
            child: ListView.builder(
              itemCount: daily["time"].length,
              itemBuilder: (context, index) {
                return Padding(
                  padding: const EdgeInsets.all(6),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      Expanded(child: Text(daily["time"][index], textAlign: TextAlign.center)),
                      Expanded(child: Text("${daily["temperature_2m_min"][index]}°C", textAlign: TextAlign.center)),
                      Expanded(child: Text("${daily["temperature_2m_max"][index]}°C", textAlign: TextAlign.center)),
                      Expanded(child: Text(getWeatherDescription(daily["weathercode"][index]), textAlign: TextAlign.center)),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      );
    }

    return const Center(child: Text("Unknown tab"));
  }

  
  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;
    final fontSize = screenHeight * 0.025;

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title:'weather app',
      home: Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.indigo.shade300,
          title: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.search),
                onPressed: () => _searchCityWeather(_searchController.text),
              ),
              Expanded(
                child: TextField(
                  controller: _searchController,
                  textAlign: TextAlign.right,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(
                    hintText: "Search city",
                    hintStyle: TextStyle(color: Colors.white70),
                    border: InputBorder.none,
                  ),
                  onChanged: _searchSuggestions,
                  onSubmitted: _searchCityWeather,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.location_on),
                onPressed: _getLocation,
              ),
            ],
          ),
        ),
        body: Column(
          children: [
            if (suggestionList.isNotEmpty)
              Container(
                color: Colors.white,
                child: Column(
                  children: suggestionList.map((s) {
                    String city = s["name"] ?? "";
                    String region = s["admin1"] ?? "";
                    String country = s["country"] ?? "";
                    
                    String display = city;
                    if (region.isNotEmpty) {
                      display += ", $region";
                    }
                    if (country.isNotEmpty) {
                      display += ", $country";
                    }

                    return ListTile(
                      title: Text(display),
                      onTap: () {
                        _searchCityWeather(city);
                        _searchController.text = city;
                      },
                    );
                  }).toList(),
                ),
              ),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  _tabContent("Currently", fontSize),
                  _tabContent("Today", fontSize),
                  _tabContent("Weekly", fontSize),
                ],
              ),
            ),
          ],
        ),
        bottomNavigationBar: BottomAppBar(
          child: TabBar(
            controller: _tabController,
            indicatorColor: Colors.indigo.shade300,
            labelColor: Colors.indigo.shade300,
            unselectedLabelColor: Colors.grey,
            tabs: const [
              Tab(icon: Icon(Icons.wb_sunny), text: "Currently"),
              Tab(icon: Icon(Icons.today), text: "Today"),
              Tab(icon: Icon(Icons.calendar_month), text: "Weekly"),
            ],
          ),
        ),
      ),
    );
  }
}