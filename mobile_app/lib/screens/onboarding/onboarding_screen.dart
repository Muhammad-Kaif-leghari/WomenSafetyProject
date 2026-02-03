import 'package:flutter/material.dart';
import 'package:mobile_app/screens/wrapper.dart';
import 'package:shared_preferences/shared_preferences.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _controller = PageController();
  int _currentPage = 0;

  final List<Map<String, String>> _onboardingData = [
    {
      "image": "assets/images/cuate.png",
      "title": "Stay close with your Bubble",
      "desc":
          "Share live locations and stay present without noise or pressure.",
    },
    {
      "image": "assets/images/amico.png",
      "title": "One tap or Shake for Immediate action",
      "desc":
          "Emergency alert functionality can send location on saved contacts, if stuck in a sticky situation.",
    },
    {
      "image": "assets/images/pana.png",
      "title": "Gather Evidence for Justice",
      "desc":
          "In cases of potential harassment, assault, or dangerous situations, discreetly recording surroundings.",
    },
    {
      "image": "assets/images/rafiki.png",
      "title": "Take Matter in your hands.",
      "desc":
          "On emergency situation easily share your live location with your friends, family, and closed ones.",
    },
  ];

  Future<void> _finishOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('seenOnboarding', true);

    if (mounted) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (context) => const Wrapper()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // Get screen height to help with positioning
    final screenHeight = MediaQuery.of(context).size.height;

    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        children: [
          // 1. The PageView (Slides)
          PageView.builder(
            controller: _controller,
            itemCount: _onboardingData.length,
            onPageChanged: (index) {
              setState(() => _currentPage = index);
            },
            itemBuilder: (context, index) {
              return _buildSlide(
                image: _onboardingData[index]['image']!,
                title: _onboardingData[index]['title']!,
                desc: _onboardingData[index]['desc']!,
                screenHeight: screenHeight,
              );
            },
          ),

          // 2. Top Right "Skip" Button (from your prototype)
          Positioned(
            top: 50,
            right: 20,
            child: TextButton(
              onPressed: _finishOnboarding,
              child: const Text(
                "Skip",
                style: TextStyle(
                  fontSize: 16,
                  color: Colors.grey, // Grey color for Skip
                ),
              ),
            ),
          ),

          // 3. Bottom Pink Curved Area (Navigation)
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            height: 220,
            child: Container(
              decoration: const BoxDecoration(
                color: Color(0xFFF48FB1), // Pink color
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(100), // The wave effect
                ),
              ),
              padding: const EdgeInsets.fromLTRB(30, 30, 30, 50),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      // Page Indicators (Dots)
                      Row(
                        children: List.generate(
                          _onboardingData.length,
                          (index) => _buildDot(index),
                        ),
                      ),

                      // Next / Finish Button
                      GestureDetector(
                        onTap: () {
                          if (_currentPage == _onboardingData.length - 1) {
                            _finishOnboarding();
                          } else {
                            _controller.nextPage(
                              duration: const Duration(milliseconds: 300),
                              curve: Curves.easeInOut,
                            );
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.3),
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                          ),
                          child: const Icon(
                            Icons.arrow_forward,
                            color: Colors.white,
                            size: 28,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // UPDATED Widget for a Single Slide
  Widget _buildSlide({
    required String image,
    required String title,
    required String desc,
    required double screenHeight,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 30.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start, // Left align text
        children: [
          SizedBox(height: screenHeight * 0.15), // Space from top
          // Image positioned to match prototype
          Center(
            child: Image.asset(
              image,
              height:
                  screenHeight * 0.35, // Takes up about 35% of screen height
              fit: BoxFit.contain,
            ),
          ),

          SizedBox(height: screenHeight * 0.05), // Space between image and text
          // Title Text
          Text(
            title,
            textAlign: TextAlign.left,
            style: const TextStyle(
              fontSize: 28, // Larger font size
              fontWeight: FontWeight.w800, // Extra Bold
              color: Colors.black, // Solid black
              height: 1.2, // Line height for multi-line titles
            ),
          ),

          const SizedBox(height: 16), // Space between title and desc
          // Description Text
          Text(
            desc,
            textAlign: TextAlign.left,
            style: TextStyle(
              fontSize: 16,
              color: Colors.grey[600], // Lighter grey color
              height: 1.5, // Good readability
            ),
          ),
        ],
      ),
    );
  }

  // Widget for the Dots (Unchanged)
  Widget _buildDot(int index) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      margin: const EdgeInsets.only(right: 8),
      height: 10,
      width: _currentPage == index ? 20 : 10, // Elongate the active dot
      decoration: BoxDecoration(
        color: _currentPage == index
            ? Colors.white
            : Colors.white.withOpacity(0.4),
        borderRadius: BorderRadius.circular(10),
      ),
    );
  }
}
