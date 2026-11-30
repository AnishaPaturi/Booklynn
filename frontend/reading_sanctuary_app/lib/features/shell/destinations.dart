import 'package:flutter/material.dart';

class NavDest {
  const NavDest(this.label, this.path, this.icon);
  final String label;
  final String path;
  final IconData icon;
}

const primaryDestinations = [
  NavDest('Home', '/home', Icons.home_outlined),
  NavDest('Library', '/library', Icons.local_library_outlined),
  NavDest('Favourites', '/favorites', Icons.favorite_outline),
  NavDest('Audiobooks', '/audiobooks', Icons.headphones_outlined),
  NavDest('Profile', '/profile', Icons.person_outline),
  NavDest('Settings', '/settings', Icons.settings_outlined),
];

/// Desktop sidebar order.
const sidebarDestinations = [
  NavDest('Home', '/home', Icons.home_outlined),
  NavDest('Library', '/library', Icons.local_library_outlined),
  NavDest('Downloads', '/downloads', Icons.download_outlined),
  NavDest('Favourites', '/favorites', Icons.favorite_outline),
  NavDest('Audiobooks', '/audiobooks', Icons.headphones_outlined),
  NavDest('DNF Shelf', '/tracker/dnf', Icons.local_fire_department_outlined),
  NavDest('Profile', '/profile', Icons.person_outline),
  NavDest('Settings', '/settings', Icons.settings_outlined),
];

final Map<String, String> _routeTitles = {
  '/dashboard': 'Home',
  '/home': 'Home',
  '/library': 'Library',
  '/downloads': 'Downloads',
  '/favorites': 'Favorites',
  '/audiobooks': 'Audiobooks',
  '/reading': 'Reading',
  '/profile': 'Profile',
  '/settings': 'Settings',
  '/sync/settings': 'Sync & Devices',
  '/storage/manage': 'Storage & Offline',
  '/journal': 'Reading Journal',
  '/journal/new': 'New Journal Entry',
  '/bookshelves': 'My Bookshelves',
  '/tracker/reading': 'Currently Reading',
  '/tracker/tbr': 'Want to Read',
  '/tracker/completed': 'Completed Books',
  '/tracker/dnf': 'Did Not Finish',
  '/highlights': 'Saved Highlights',
  '/quotes': 'Favorite Quotes',
  '/search': 'Search',
  '/help': 'Help & Support',
  '/library/discover': 'Discover Books',
  '/library/add': 'Add Book',
  '/library/add-manual': 'Add Book',
};

String titleFor(String location) {
  if (location.startsWith('/book/')) return 'Book Details';
  if (location.startsWith('/bookshelf/')) return 'Bookshelf';
  if (_routeTitles.containsKey(location)) return _routeTitles[location]!;
  for (final d in [...sidebarDestinations, ...primaryDestinations]) {
    if (d.path == location) return d.label;
  }
  return 'Booklynn';
}

/// Top-level screens show the menu; everything else shows a back button.
const _detailPaths = {
  '/library/discover',
  '/library/add',
  '/library/add-manual',
  '/journal/new',
  '/search',
  '/sync/settings',
  '/storage/manage',
};

bool isDetailRoute(String location) =>
    location.startsWith('/book/') || location.startsWith('/bookshelf/') || _detailPaths.contains(location);
