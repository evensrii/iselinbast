#!/usr/bin/perl
# Builds the website from src/ into an output folder (default: docs).
#
#   perl tools/build.pl            -> builds into docs/
#   perl tools/build.pl site       -> builds into site/
#   perl tools/build.pl --base /iselinbast   -> builds into docs/ for https://evensrii.github.io/iselinbast/
#
# src/pages/**.html   one file per page: a header block ("key: value" lines), a line "---", then the HTML content.
#                     The path decides the address: src/pages/kunstformer/maleri.html -> /kunstformer/maleri/
# src/assets, src/img, src/media   copied as they are.
#
# Header keys
#   title     page title (required)            menu    which top menu item is highlighted
#   layout    page | artform | exhibition      eyebrow small line above the title
#   intro     short lead paragraph             description   text for search engines (optional)
#   artform pages:     kind (label in the random gallery), sort (order in the menu)
#   exhibition pages:  group (own | other), year, start (YYYY-MM-DD, for sorting), venue, place, dates, note, poster
use strict; use warnings; use utf8;
use File::Find; use File::Path qw(make_path remove_tree); use File::Copy qw(copy); use File::Basename qw(dirname);
binmode STDOUT, ':utf8';

my $ROOT = dirname(dirname(__FILE__)); $ROOT = '.' if $ROOT eq '';
my $SRC  = "$ROOT/src";
use Getopt::Long;
# --base /iselinbast  builds the site for a sub-folder address such as https://evensrii.github.io/iselinbast/
#                     (no CNAME, and search engines are asked not to index it)
my $BASE = '';
GetOptions('base=s' => \$BASE) or die "usage: perl tools/build.pl [--base /folder] [outdir]\n";
$BASE =~ s{/+$}{}; $BASE = "/$BASE" if $BASE ne '' && $BASE !~ m{^/};
my $OUT  = "$ROOT/" . ($ARGV[0] // 'docs');
my $SITE = $BASE ? "https://evensrii.github.io$BASE" : 'https://iselinbast.no';

# ---------------------------------------------------------------- read pages
my @pages;
find({ no_chdir => 1, wanted => sub {
  return unless /\.html$/;
  my $file = $File::Find::name;
  open my $in, '<:utf8', $file or die "$file: $!"; local $/; my $raw = <$in>; close $in;
  $raw =~ s/\r\n/\n/g;
  my ($head, $body) = split /^---\s*$/m, $raw, 2;
  die "$file: missing '---' line\n" unless defined $body;
  my %p = (body => $body);
  for (split /\n/, $head) { $p{$1} = $2 if /^\s*(\w+)\s*:\s*(.*?)\s*$/ }
  die "$file: missing title\n" unless $p{title};
  (my $rel = $file) =~ s{^\Q$SRC\E/pages/}{}; $rel =~ s/\.html$//;
  $rel =~ s{(^|/)index$}{};
  $p{path} = $rel eq '' ? '/' : "/$rel/";
  $p{layout} //= 'page';
  push @pages, \%p;
}}, "$SRC/pages");
my %byPath = map { $_->{path} => $_ } @pages;

my @artforms = sort { ($a->{sort} // 99) <=> ($b->{sort} // 99) } grep { $_->{layout} eq 'artform' } @pages;
my @exhibitions = sort { ($b->{start} // $b->{year} // 0) cmp ($a->{start} // $a->{year} // 0) } grep { $_->{layout} eq 'exhibition' } @pages;
my @own   = grep { ($_->{group} // 'own') eq 'own' } @exhibitions;
my @other = grep { ($_->{group} // '') eq 'other' } @exhibitions;

# ---------------------------------------------------------------- menu
my @MENU = (
  ['Om kunstneren', '/om-kunstneren/', [
    ['Iselin Bast', '/om-kunstneren/'], ['Atelier', '/om-kunstneren/atelier/'], ['Havehuset', '/om-kunstneren/havehuset/'],
    ['Svenner fyr', '/om-kunstneren/svenner-fyr/'], ['Videoer', '/om-kunstneren/videoer/'] ]],
  ['Kunstformer', '/kunstformer/', [ map { [$_->{title}, $_->{path}] } @artforms ]],
  ['Utstillinger', '/utstillinger/', [ ['Alle utstillinger', '/utstillinger/'], (map { [ "$_->{title} – $_->{year}", $_->{path} ] } @own[0 .. 3]), ['Andre utstillinger', '/utstillinger/#andre'] ]],
  ['Iselins elever', '/elever/'],
  ['Chrix Dahl-katalog', '/chrix-dahl/'],
  ['CV', '/cv/'],
);

sub esc { my $s = shift // ''; $s =~ s/&/&amp;/g; $s =~ s/</&lt;/g; $s =~ s/>/&gt;/g; $s =~ s/"/&quot;/g; $s }
# "Med X og Y" is shown as  Med | X og Y ; any other note as  Om | note
sub note_fact { my $n = shift // ''; return $n =~ /^Med (.+)/ ? ['Med', $1] : ['Om', $n] }
sub thumb { my $s = shift // ''; $s =~ s{/(\d+\.jpg)$}{/t/$1}; $s }

sub header_html {
  my $active = shift // '';
  my $nav = join '', map {
    my ($label, $href, $kids) = @$_;
    my $cls = join ' ', grep { $_ } ($kids ? 'has-sub' : ''), ($label eq $active ? 'active' : '');
    my $sub = $kids ? '<ul class="submenu">' . join('', map { "<li><a href=\"$_->[1]\">" . esc($_->[0]) . '</a></li>' } @$kids) . '</ul>' : '';
    "<li class=\"$cls\"><a href=\"$href\">" . esc($label) . "</a>$sub</li>";
  } @MENU;
  return <<"HTML";
<header class="topbar"><div class="wrap">
  <a class="brand" href="/"><span class="brand-name">Iselin Bast</span><span class="brand-sub">Tegner · grafiker · maler</span></a>
  <button class="menu-toggle" type="button" aria-expanded="false">Meny</button>
  <nav aria-label="Hovedmeny"><ul class="menu">$nav</ul></nav>
</div></header>
HTML
}

my $FOOTER = <<'HTML';
<footer class="footer"><div class="wrap">
  <div><a class="brand" href="/"><span class="brand-name">Iselin Bast</span><span class="brand-sub">Tegner · grafiker · maler</span></a>
    <p style="margin-top:18px;max-width:26em">Atelier, utstillingslokale og bolig i Fuglevik utenfor Stavern.</p></div>
  <div><h4>Kontakt</h4><p><a href="mailto:iselinbast@gmail.com">iselinbast@gmail.com</a></p><p><a href="tel:+4792091509">+47 920 91 509</a></p></div>
  <div><h4>Snarveier</h4><p><a href="/utstillinger/">Utstillinger</a></p><p><a href="/kunstformer/">Kunstformer</a></p><p><a href="/cv/">CV</a></p></div>
  <div class="small">© Iselin Bast</div>
</div></footer>
HTML

sub page_html {
  my (%a) = @_;
  my $title = $a{title} eq 'Iselin Bast' ? 'Iselin Bast – tegner, grafiker og maler' : "$a{title} – Iselin Bast";
  my $desc = esc($a{description} // 'Iselin Bast – tegner, grafiker og maler i Fuglevik ved Stavern.');
  my $extra = $a{scripts} // '';
  return <<"HTML";
<!DOCTYPE html>
<html lang="nb">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>@{[esc($title)]}</title>
<meta name="description" content="$desc">
<link rel="canonical" href="$SITE$a{path}">
<meta property="og:title" content="@{[esc($title)]}">
<meta property="og:description" content="$desc">
<meta property="og:url" content="$SITE$a{path}">
@{[ $a{image} ? qq{<meta property="og:image" content="$SITE$a{image}">\n} : '' ]}<link rel="icon" href="/assets/favicon.svg" type="image/svg+xml">
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
<link href="https://fonts.googleapis.com/css2?family=Cormorant+Garamond:ital,wght\@0,400;0,500;1,400&amp;family=EB+Garamond:ital\@0;1&amp;family=Jost:wght\@400;500&amp;display=swap" rel="stylesheet">
<link rel="stylesheet" href="/assets/style.css">
</head>
<body class="layout-$a{layout}">
@{[ header_html($a{menu}) ]}
<main>
$a{main}
</main>
$FOOTER
$extra<script src="/assets/site.js" defer></script>
</body>
</html>
HTML
}

sub write_file {
  my ($path, $content) = @_;
  make_path(dirname($path));
  open my $o, '>:utf8', $path or die "$path: $!"; print $o $content; close $o;
}
sub out_for { my $p = shift; return $p eq '/' ? "$OUT/index.html" : "$OUT$p" . 'index.html' }

sub poster_card {
  my $e = shift;
  my $img = $e->{poster} ? '<div class="img"><img src="' . esc(thumb($e->{poster})) . '" alt="Plakat: ' . esc($e->{title}) . '" loading="lazy"></div>' : '<div class="img empty"></div>';
  my $where = join ', ', grep { $_ } $e->{venue}, $e->{place};
  return "<a class=\"poster\" href=\"$e->{path}\">$img<div class=\"meta\"><span class=\"year\">$e->{year}</span><h3>" . esc($e->{title}) .
         "</h3><p>" . esc($where) . "<br>" . esc($e->{dates}) . "</p></div></a>";
}
sub ex_item {
  my $e = shift;
  my $img = $e->{poster} ? '<img src="' . esc(thumb($e->{poster})) . '" alt="" loading="lazy">' : '<span class="noimg"></span>';
  my $where = join ', ', grep { $_ } $e->{venue}, $e->{place};
  return "<a class=\"ex-item\" href=\"$e->{path}\">$img<div><h3>" . esc($e->{title}) . "</h3><p>" . esc($where) . ' · ' . esc($e->{dates}) . '</p>' .
         ($e->{note} ? '<p><em>' . esc($e->{note}) . '</em></p>' : '') . '</div></a>';
}
sub first_image { my $b = shift // ''; return $b =~ m{<a href="(/img/[^"]+)"} ? $1 : undef }

# ---------------------------------------------------------------- build
remove_tree($_) for grep { -e } map { "$OUT/$_" } qw(assets img media om-kunstneren kunstformer utstillinger elever chrix-dahl cv);
make_path($OUT);

for my $p (@pages) {
  my $main;
  my $eyebrow = $p->{eyebrow} ? '<p class="eyebrow">' . esc($p->{eyebrow}) . '</p>' : '';
  my $intro = $p->{intro} ? '<p class="lede">' . esc($p->{intro}) . '</p>' : '';

  if ($p->{layout} eq 'home') {
    my $posters = join "\n", map { poster_card($_) } @own[0 .. 3];
    my $chips = join '', map { "<a href=\"$_->{path}\">" . esc($_->{title}) . '</a>' } @artforms;
    ($main = $p->{body}) =~ s/\{\{recent_exhibitions\}\}/$posters/;
    $main =~ s/\{\{artform_links\}\}/$chips/g;
  }
  elsif ($p->{layout} eq 'exhibition') {
    my $where = join ', ', grep { $_ } $p->{venue}, $p->{place};
    my $facts = join '', map { $_->[1] ? '<div><dt>' . $_->[0] . '</dt><dd>' . esc($_->[1]) . '</dd></div>' : '' }
      (['Sted', $where], ['Periode', $p->{dates}], note_fact($p->{note}));
    my $poster = $p->{poster} ? '<figure class="ex-poster"><a href="' . esc($p->{poster}) . '"><img src="' . esc($p->{poster}) . '" alt="Plakat: ' . esc($p->{title}) . '"></a></figure>' : '';
    # the poster is shown in the header, so leave it out of the gallery below
    $p->{body} =~ s{\s*<figure><a href="\Q$p->{poster}\E">.*?</figure>}{}s if $p->{poster};
    $p->{body} =~ s{<div class="gallery">\s*</div>\s*}{}s;
    my $label = ($p->{group} // '') eq 'other' ? 'Andre utstillinger' : 'Utstillinger';
    my $back = ($p->{group} // '') eq 'other' ? '/utstillinger/#andre' : '/utstillinger/';
    $main = <<"HTML";
<div class="wrap">
  <p class="crumbs"><a href="/utstillinger/">Utstillinger</a> / $p->{year}</p>
  <div class="ex-head@{[ $poster ? '' : ' no-poster' ]}">
    <div><p class="eyebrow">$p->{year} · @{[esc($p->{venue})]}</p><h1>@{[esc($p->{title})]}</h1>$intro<dl class="ex-facts">$facts</dl></div>
    $poster
  </div>
</div>
<div class="wrap content">$p->{body}</div>
<div class="wrap"><p class="back"><a class="link-arrow back-arrow" href="$back">Tilbake til $label</a></p></div>
HTML
  }
  elsif ($p->{layout} eq 'artform') {
    my $others = join '', map { "<a href=\"$_->{path}\"" . ($_ == $p ? ' class="on"' : '') . '>' . esc($_->{title}) . '</a>' } @artforms;
    $main = <<"HTML";
<div class="wrap page-head"><p class="eyebrow"><a href="/kunstformer/">Kunstformer</a></p><h1>@{[esc($p->{title})]}</h1>$intro
  <div class="filter">$others</div></div>
<div class="wrap content">$p->{body}</div>
HTML
  }
  else {
    $main = <<"HTML";
<div class="wrap page-head">$eyebrow<h1>@{[esc($p->{title})]}</h1>$intro</div>
<div class="wrap content">$p->{body}</div>
HTML
  }
  # list placeholders available on any page
  $main =~ s/\{\{exhibitions_own\}\}/
    my %y; push @{ $y{$_->{year}} }, $_ for @own;
    join "\n", map { my $yr = $_; "<div class=\"year-group\" id=\"y$yr\"><div class=\"y\">$yr<\/div><div class=\"ex-list\">" . join('', map { ex_item($_) } @{ $y{$yr} }) . '<\/div><\/div>' } sort { $b <=> $a } keys %y
  /ge;
  $main =~ s/\{\{exhibition_years\}\}/
    my %y = map { $_->{year} => 1 } @own; join '', map { "<a href=\"#y$_\">$_<\/a>" } sort { $b <=> $a } keys %y
  /ge;
  $main =~ s/\{\{exhibitions_other\}\}/join '', map { ex_item($_) } @other/ge;
  $main =~ s/\{\{artform_cards\}\}/
    join "\n", map { my $img = $_->{cover} || first_image($_->{body}); "<a class=\"form-card\" href=\"$_->{path}\">" .
      ($img ? '<div class="img"><img src="' . thumb($img) . '" alt="" loading="lazy"><\/div>' : '') . '<h3>' . esc($_->{title}) . '<\/h3><\/a>' } @artforms
  /ge;

  my $scripts = $p->{layout} eq 'home' ? qq{<script src="/assets/artworks.js" defer></script>\n} : '';
  write_file(out_for($p->{path}), page_html(%$p, main => $main, scripts => $scripts, image => $p->{poster} // first_image($p->{body})));
}

# ---------------------------------------------------------------- random-gallery data from the art-form pages
my @art;
for my $p (@artforms) {
  while ($p->{body} =~ m{<figure[^>]*>\s*<a href="(/img/[^"]+)">.*?</a>(?:<figcaption>(.*?)</figcaption>)?</figure>}sg) {
    my ($full, $cap) = ($1, $2 // '');
    next if $p->{body} =~ /data-no-random[^>]*>\s*<a href="\Q$full\E"/;
    my %o = (f => $full, t => thumb($full), kind => $p->{kind} // $p->{title}, page => $p->{path}, title => $cap);
    push @art, '{' . join(',', map { "$_:\"" . js($o{$_}) . '"' } qw(f t kind page title)) . '}';
  }
}
sub js { my $s = shift // ''; $s =~ s/&quot;/"/g; $s =~ s/&lt;/</g; $s =~ s/&gt;/>/g; $s =~ s/&amp;/&/g; $s =~ s/\\/\\\\/g; $s =~ s/"/\\"/g; $s }
make_path("$OUT/assets");
write_file("$OUT/assets/artworks.js", "// Generated by tools/build.pl from the art-form pages. Do not edit.\nwindow.ARTWORKS = [\n  " . join(",\n  ", @art) . "\n];\n");

# ---------------------------------------------------------------- redirects from the old addresses
my %REDIRECT = (
  '21658444' => '/utstillinger/', '21658444/index' => '/utstillinger/',
  '21658444/441247425' => '/utstillinger/gjennom-dagens-oyne-2019/', '21658444/443187398' => '/utstillinger/til-tyra-2018/',
  '21658444/21658467' => '/utstillinger/tonsberg-2018/', '21658444/419402221' => '/utstillinger/fuglevik-2017/',
  '21658444/432375295' => '/utstillinger/juleutstilling-2016/', '21658444/419401777' => '/utstillinger/litt-naermere-2016/',
  '21658444/419401907' => '/utstillinger/litt-naermere-2016/', '21658444/21658481' => '/utstillinger/fuglevik-2015/',
  '21658444/21658480' => '/utstillinger/fuglevik-2014/', '21658444/21658476' => '/utstillinger/minneblikk-2010/',
  '21658444/21658475' => '/utstillinger/minneblikk-2010/', '21658444/21658473' => '/utstillinger/minneblikk-2010/',
  '21658444/21658469' => '/utstillinger/bilder-host-2010/', '21658444/21658469/index' => '/utstillinger/bilder-host-2010/',
  '21658444/21658469/21658469_38114771' => '/utstillinger/bilder-host-2010/',
  '21658444/21658465' => '/utstillinger/radhusgalleriet-2009/', '21658444/21658464' => '/utstillinger/blikk-2009/',
  '21658444/21658471' => '/utstillinger/nesbyen-2009/',
  '21658445' => '/kunstformer/maleri/', '21658445/index' => '/kunstformer/maleri/',
  '21658445/21658445_24826842' => '/kunstformer/maleri/', '21658445/21658445_27796802' => '/kunstformer/maleri/',
  '21658446' => '/om-kunstneren/', '21658446/index' => '/om-kunstneren/', '21658446/21658452' => '/om-kunstneren/',
  '21658446/440384008' => '/elever/', '21658447' => '/cv/', '21658448' => '/cv/',
  '21658449' => '/utstillinger/hermine-david-2004/', '21658449/index' => '/utstillinger/hermine-david-2004/',
  '21658449/21658472' => '/utstillinger/hermine-david-2004/',
  '21658450' => '/chrix-dahl/', '21658451' => '/om-kunstneren/havehuset/', '21658453' => '/om-kunstneren/svenner-fyr/',
  '21658454' => '/kunstformer/litografier/', '21658455' => '/kunstformer/pastell/', '21658456' => '/kunstformer/dyptrykk/',
  '21658457' => '/kunstformer/litografier/', '21658459' => '/kunstformer/sukkerakvatint/', '21658460' => '/kunstformer/akvatint/',
  '21658461' => '/kunstformer/strektegning/',
  '21658477' => '/om-kunstneren/videoer/', '21658477/index' => '/om-kunstneren/videoer/',
  '21658477/21658478' => '/utstillinger/fuglevik-2015/', '21658477/21658479' => '/om-kunstneren/videoer/',
  '435626173' => '/', '435626173/21658458' => '/kunstformer/maleri/',
);
for my $old (sort keys %REDIRECT) {
  my $to = $REDIRECT{$old};
  write_file("$OUT/$old.html", qq{<!DOCTYPE html>\n<html lang="nb"><head><meta charset="utf-8"><title>Flyttet</title>\n} .
    qq{<link rel="canonical" href="$SITE$to"><meta http-equiv="refresh" content="0; url=$to">\n} .
    qq{<meta name="robots" content="noindex"></head><body><p>Siden har flyttet: <a href="$to">$SITE$to</a></p></body></html>\n});
}

# ---------------------------------------------------------------- static files, sitemap, 404
sub copy_tree {
  my ($from, $to) = @_;
  return unless -d $from;
  find({ no_chdir => 1, wanted => sub {
    return unless -f;
    (my $rel = $File::Find::name) =~ s{^\Q$from\E/}{};
    make_path(dirname("$to/$rel")); copy($File::Find::name, "$to/$rel") or die "copy $rel: $!";
  }}, $from);
}
copy_tree("$SRC/assets", "$OUT/assets");
copy_tree("$SRC/img", "$OUT/img");
copy_tree("$SRC/media", "$OUT/media");
if ($BASE) { unlink "$OUT/CNAME" } else { copy("$SRC/CNAME", "$OUT/CNAME") if -f "$SRC/CNAME" }
write_file("$OUT/.nojekyll", '');
write_file("$OUT/sitemap.xml", qq{<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n} .
  join('', map { "  <url><loc>$SITE$_->{path}</loc></url>\n" } sort { $a->{path} cmp $b->{path} } @pages) . "</urlset>\n");
write_file("$OUT/robots.txt", "User-agent: *\nAllow: /\nSitemap: $SITE/sitemap.xml\n");
write_file("$OUT/404.html", page_html(title => 'Fant ikke siden', path => '/404.html', layout => 'page', menu => '',
  main => '<div class="wrap page-head"><p class="eyebrow">404</p><h1>Fant ikke siden</h1><p class="lede">Siden finnes ikke, eller den har flyttet. Prøv menyen over, eller gå til <a href="/">forsiden</a>.</p></div>'));

# ---------------------------------------------------------------- sub-folder build: prefix every site-relative address
if ($BASE) {
  find({ no_chdir => 1, wanted => sub {
    return unless /\.(html|js|css|txt)$/;
    my $f = $File::Find::name;
    open my $i, '<:utf8', $f or die; my $c = do { local $/; <$i> }; close $i;
    my $o = $c;
    $c =~ s{\b(href|src|content|poster|data-page)="/(?!/)}{$1="$BASE/}g;
    $c =~ s{url=/(?!/)}{url=$BASE/}g;
    $c =~ s{url\(/(?!/)}{url($BASE/}g;
    $c =~ s{(\b[ftp]|page):"/(?!/)}{$1:"$BASE/}g if $f =~ /artworks\.js$/;
    $c =~ s{\[href\^="/img/"\]}{[href^="$BASE/img/"]}g;
    $c =~ s{<meta charset="utf-8">}{<meta charset="utf-8">\n<meta name="robots" content="noindex">} if $f =~ /\.html$/ && $c !~ /name="robots"/;
    $c =~ s{^Allow: /$}{Disallow: /}m if $f =~ /robots\.txt$/;
    if ($c ne $o) { open my $w, '>:utf8', $f or die; print $w $c; close $w }
  }}, $OUT);
}

printf "Built %d pages (%d exhibitions, %d art forms, %d artworks in the random gallery) into %s\n",
  scalar @pages, scalar @exhibitions, scalar @artforms, scalar @art, $OUT;
