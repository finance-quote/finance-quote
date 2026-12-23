#!/usr/bin/perl -w
# vi: set ts=2 sw=2 noai ic showmode showmatch:

# Offline tests for Finance::Quote::CurrencyRates::ExchangeratesDev, using a
# stand-in for the user agent. The online test is in currency.t.

use strict;
use warnings;
use Test::More;

use Finance::Quote;
use Finance::Quote::CurrencyRates::ExchangeratesDev;

package FakeReply {
  sub new { my ($class, $code, $content) = @_; return bless {code => $code, content => $content}, $class }
  sub code { $_[0]->{code} }
  sub content { $_[0]->{content} }
}

package FakeUA {
  sub new { my ($class, @replies) = @_; return bless {replies => [@replies], calls => []}, $class }
  sub get { my ($this, $url, %headers) = @_; push @{$this->{calls}}, [$url, \%headers]; return shift @{$this->{replies}} }
}

package main;

my $ok = '{"success":true,"data":{"base":"JPY","quote":"USD","rate":0.006184911537210,"as_of":"2026-12-22T00:00:00Z"}}';

my $rates = Finance::Quote::CurrencyRates::ExchangeratesDev->new({API_KEY => 'test-key'});

my $ua = FakeUA->new(FakeReply->new(200, $ok));
my ($from, $to) = $rates->multipliers($ua, 'JPY', 'USD');
is($from, 1.0, 'from multiplier');
cmp_ok(abs($to - 0.00618491153721), '<', 1e-15, 'rate keeps its small digits (no rounding to 6 places)');
my ($url, $headers) = @{$ua->{calls}[0]};
is($url, 'https://api.exchangerates.dev/v1/rates/JPY/USD?decimal_places=15', 'request address');
is($headers->{'X-API-Key'}, 'test-key', 'key sent in the X-API-Key header');
unlike($url, qr/test-key/, 'key is not in the address');

is_deeply([$rates->multipliers(FakeUA->new(FakeReply->new(401, '{"success":false,"error":{"code":"invalid_api_key"}}')), 'USD', 'EUR')], [], '401 gives no rate');
is_deeply([$rates->multipliers(FakeUA->new(FakeReply->new(400, '{"success":false,"error":{"code":"invalid_asset"}}')), 'ZZZ', 'EUR')], [], 'unsupported code gives no rate');
is_deeply([$rates->multipliers(FakeUA->new(FakeReply->new(200, '<html>oops</html>')), 'USD', 'EUR')], [], 'a reply that is not JSON gives no rate');
is_deeply([$rates->multipliers(FakeUA->new(FakeReply->new(200, '{"success":true,"data":{"rate":0}}')), 'USD', 'EUR')], [], 'a zero rate gives no rate');
is_deeply([$rates->multipliers(FakeUA->new(FakeReply->new(200, '{"success":true,"data":{"rate":"abc"}}')), 'USD', 'EUR')], [], 'a rate that is not a number gives no rate');
is_deeply([$rates->multipliers(FakeUA->new(FakeReply->new(200, '{"success":true,"data":{}}')), 'USD', 'EUR')], [], 'a reply with no rate gives no rate');
is_deeply([$rates->multipliers(FakeUA->new(FakeReply->new(200, '{"success":true,"data":{"rate":true}}')), 'USD', 'EUR')], [], 'a boolean rate gives no rate');
is_deeply([$rates->multipliers(FakeUA->new(FakeReply->new(200, '{"success":true,"data":{"rate":"1e999"}}')), 'USD', 'EUR')], [], 'an absurdly large rate gives no rate');

# A currency code is escaped in the address.
my $ua2 = FakeUA->new(FakeReply->new(400, '{}'));
$rates->multipliers($ua2, 'U/D', 'EUR');
like($ua2->{calls}[0][0], qr{/rates/U%2FD/EUR\?}, 'code is escaped');

# No key: no request.
{
  local $ENV{EXCHANGERATES_API_KEY};
  my $nokey = Finance::Quote::CurrencyRates::ExchangeratesDev->new();
  my $ua3 = FakeUA->new(FakeReply->new(200, $ok));
  is_deeply([$nokey->multipliers($ua3, 'JPY', 'USD')], [], 'no key gives no rate');
  is(scalar @{$ua3->{calls}}, 0, 'and sends no request');
}

# The key can come from the environment; an explicit key wins.
{
  local $ENV{EXCHANGERATES_API_KEY} = 'env-key';
  my $envkey = Finance::Quote::CurrencyRates::ExchangeratesDev->new();
  my $ua4 = FakeUA->new(FakeReply->new(200, $ok));
  $envkey->multipliers($ua4, 'JPY', 'USD');
  is($ua4->{calls}[0][1]{'X-API-Key'}, 'env-key', 'key from the environment');

  my $explicit = Finance::Quote::CurrencyRates::ExchangeratesDev->new({API_KEY => 'arg-key'});
  my $ua5 = FakeUA->new(FakeReply->new(200, $ok));
  $explicit->multipliers($ua5, 'JPY', 'USD');
  is($ua5->{calls}[0][1]{'X-API-Key'}, 'arg-key', 'explicit key wins');
}

# Finance::Quote loads it, converts with it, and returns undef on failure.
my $q = do {
  local $ENV{EXCHANGERATES_API_KEY};
  Finance::Quote->new(currency_rates => {order => ['ExchangeratesDev'], exchangeratesdev => {API_KEY => 'test-key'}});
};
ok($q, 'Finance::Quote accepts the module');
{
  no warnings 'redefine';
  my $seen = FakeUA->new(FakeReply->new(200, $ok));
  local $ENV{EXCHANGERATES_API_KEY};
  local *Finance::Quote::get_user_agent = sub { $seen };
  my $v = $q->currency('1000000 JPY', 'USD');
  cmp_ok(abs($v - 6184.91153721), '<', 0.0001, 'currency() converts with the rate');
  is($seen->{calls}[0][1]{'X-API-Key'}, 'test-key', 'the key from the currency_rates option reaches the request');
  local *Finance::Quote::get_user_agent = sub { FakeUA->new(FakeReply->new(400, '{}')) };
  is($q->currency('20.12 ZZZ', 'GBP'), undef, 'currency() returns undef on failure');
}

done_testing();
