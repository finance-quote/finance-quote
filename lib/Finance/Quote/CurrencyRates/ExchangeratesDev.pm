#!/usr/bin/perl -w
# vi: set ts=2 sw=2 noai ic showmode showmatch:

#    This file is part of Finance::Quote.
#
#    Finance::Quote is free software: you can redistribute it and/or
#    modify it under the terms of the GNU General Public License as
#    published by the Free Software Foundation, either version 2 of
#    the License, or (at your option) any later version.
#
#    Finance::Quote is distributed in the hope that it will be useful,
#    but WITHOUT ANY WARRANTY; without even the implied warranty of
#    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU
#    General Public License for more details.
#
#    You should have received a copy of the GNU General Public License
#    along with Finance::Quote.
#    If not, see <https://www.gnu.org/licenses/>.
#

package Finance::Quote::CurrencyRates::ExchangeratesDev;

use strict;
use warnings;

use constant DEBUG => $ENV{DEBUG};
use if DEBUG, 'Smart::Comments';

use JSON;
use URI::Escape qw(uri_escape);

# VERSION

sub parameters {
  return ('API_KEY');
}

sub new
{
  my $self = shift;
  my $class = ref($self) || $self;

  my $this = {};
  bless $this, $class;

  my $args = shift;

  # The key can come from the environment, as for the TwelveData and
  # UniRate modules. An explicit API_KEY in $args overrides it.
  $this->{API_KEY} = $ENV{'EXCHANGERATES_API_KEY'};
  $this->{API_KEY} = $args->{API_KEY} if (ref $args eq 'HASH') and (exists $args->{API_KEY});

  return $this;
}

sub multipliers
{
  my ($this, $ua, $from, $to) = @_;

  # Without a key the API answers 401, so do not send the request.
  return unless defined $this->{API_KEY} and length $this->{API_KEY};

  # decimal_places=15 stops a small rate such as JPY to USD being rounded to
  # the API's default of 6 places.
  my $url = 'https://api.exchangerates.dev/v1/rates/'
      . uri_escape($from) . '/' . uri_escape($to)
      . '?decimal_places=15';

  # The key goes in a header, so it does not end up in server or proxy logs.
  my $reply = $ua->get($url,
      'Accept'     => 'application/json',
      'X-API-Key'  => $this->{API_KEY},
      'User-Agent' => 'finance-quote-exchangeratesdev/0.01');

  return unless ($reply->code == 200);

  my $body = $reply->content;

  ### HTTP body: $body

  my $json_data = eval { JSON::decode_json $body };
  return if $@ or ref $json_data ne 'HASH';

  return unless $json_data->{'success'} and ref $json_data->{'data'} eq 'HASH';

  my $rate = $json_data->{'data'}->{'rate'};

  ### Rate from JSON: $rate

  return unless defined $rate and not ref $rate and $rate =~ /^[0-9]*\.?[0-9]+(?:[eE][-+]?[0-9]+)?$/ and $rate > 0 and $rate < 1e30;

  return (1.0, $rate + 0);
}


1;

__END__

=head1 NAME

Finance::Quote::CurrencyRates::ExchangeratesDev - Obtain currency rates from
https://exchangerates.dev

=head1 SYNOPSIS

    use Finance::Quote;

    $q = Finance::Quote->new(currency_rates => {order => ['ExchangeratesDev'],
                                                exchangeratesdev => {API_KEY => ...}});

    $value = $q->currency('18.99 EUR', 'USD');

=head1 DESCRIPTION

This module fetches currency rates from https://exchangerates.dev and provides
data to Finance::Quote to convert the first argument to the equivalent value
in the currency indicated by the second argument.

The rates are daily reference rates for fiat currencies. A date with no
rate, such as a weekend, uses the most recent earlier rate. Crypto and
precious metals are not supported by this module.

This module is not the default currency conversion module for a Finance::Quote
object.

=head1 API_KEY

https://exchangerates.dev requires users to register and obtain an API key.
There is a free plan, and commercial use is permitted.

The API key can be set by setting the environment variable
"EXCHANGERATES_API_KEY" or by providing an 'exchangeratesdev' hash inside the
'currency_rates' hash to Finance::Quote->new as in the synopsis above. An
explicit value in the hash overrides the environment variable. The key is
sent in the X-API-Key request header.

=head1 Terms & Conditions

Use of https://exchangerates.dev is governed by any terms & conditions of that
site.

Finance::Quote is released under the GNU General Public License, version 2,
which explicitly carries a "No Warranty" clause.

=cut
